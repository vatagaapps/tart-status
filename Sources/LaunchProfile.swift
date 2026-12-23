import Foundation
import Virtualization

struct FolderShare: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var path: String
    var readOnly = true
}

/// A macOS interface actually offered by Virtualization.framework for bridging.
/// Tart uses this same API, not arbitrary interface names from user input.
struct BridgeInterface: Identifiable, Equatable, Sendable {
    let id: String
    let displayName: String

    static var available: [Self] {
        VZBridgedNetworkInterface.networkInterfaces.map {
            Self(id: $0.identifier, displayName: $0.localizedDisplayName ?? $0.identifier)
        }.sorted { $0.id.localizedStandardCompare($1.id) == .orderedAscending }
    }
}

struct NetworkProfile: Codable, Equatable, Sendable {
    enum Mode: String, Codable, CaseIterable, Sendable { case nat, bridged }
    var mode: Mode = .nat
    var interfaceID: String? = nil

    func arguments(availableInterfaceIDs: Set<String>) throws -> [String] {
        guard mode == .bridged else { return [] }
        guard let id = interfaceID, !id.isEmpty, id != "list", id.count <= 64,
              id.unicodeScalars.allSatisfy({
                  CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-").contains($0)
              }), id.first != "-", availableInterfaceIDs.contains(id) else {
            throw Tart.Failure(message: L10n.text("Выберите доступный интерфейс сетевого моста."))
        }
        return ["--net-bridged=\(id)"]
    }
}

struct LaunchProfile: Codable, Equatable, Sendable {
    var folders: [FolderShare] = []
    var network = NetworkProfile()
    var suspendable: Bool = false

    init(folders: [FolderShare] = [], network: NetworkProfile = NetworkProfile(), suspendable: Bool = false) {
        self.folders = folders
        self.network = network
        self.suspendable = suspendable
    }

    enum CodingKeys: String, CodingKey { case folders, network, suspendable }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        folders = try container.decodeIfPresent([FolderShare].self, forKey: .folders) ?? []
        network = try container.decodeIfPresent(NetworkProfile.self, forKey: .network) ?? NetworkProfile()
        suspendable = try container.decodeIfPresent(Bool.self, forKey: .suspendable) ?? false
    }

    func arguments(name: String, graphics: Bool, availableInterfaceIDs: Set<String>? = nil) throws -> [String] {
        guard !name.isEmpty, !name.hasPrefix("-") else {
            throw Tart.Failure(message: L10n.text("Недопустимое имя ВМ."))
        }
        var args = ["run"]
        if !graphics { args.append("--no-graphics") }
        // Existing profiles remain NAT with ordinary startup. A bridge never
        // silently falls back to NAT if its selected host interface disappears.
        if network.mode == .bridged {
            args += try network.arguments(availableInterfaceIDs: availableInterfaceIDs ?? Set(BridgeInterface.available.map(\.id)))
        }
        if suspendable {
            guard folders.isEmpty, network.mode == .nat else {
                throw Tart.Failure(message: L10n.text("Сон пока доступен только без общих папок и с сетью NAT."))
            }
            args.append("--suspendable")
        }
        var names = Set<String>()
        for folder in folders {
            var isDirectory: ObjCBool = false
            guard !folder.name.isEmpty, !folder.name.contains(":"),
                  !folder.name.contains("/"), folder.name != ".", folder.name != "..",
                  names.insert(folder.name).inserted,
                  folder.path.hasPrefix("/"), !folder.path.contains(":"),
                  FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory),
                  isDirectory.boolValue else {
                throw Tart.Failure(message: L10n.format("Проверьте имя и путь общей папки: %@", folder.name))
            }
            args.append("--dir=\(folder.name):\(folder.path)\(folder.readOnly ? ":ro" : "")")
        }
        args.append(name)
        return args
    }
}
