import Foundation

enum WidgetAction: String, Codable, Sendable { case refresh, start, gui, stop }

struct WidgetRequest: Codable, Sendable {
    let id: UUID
    let date: Date
    let name: String
    let action: WidgetAction

    init(name: String, action: WidgetAction, date: Date = .now, id: UUID = UUID()) {
        self.id = id; self.date = date; self.name = name; self.action = action
    }

    func valid(at now: Date = .now) -> Bool {
        let age = now.timeIntervalSince(date)
        return age >= -2 && age <= 15 && name.count <= 100 &&
            !name.hasPrefix("-") && !name.contains("/") &&
            (action == .refresh ? name.isEmpty : !name.isEmpty)
    }
}

struct WidgetAcknowledgement: Codable, Sendable {
    let id: UUID
    let message: String
}

enum WidgetMailbox {
    static var directory: URL? {
        Snapshot.url?.deletingLastPathComponent().appendingPathComponent("Requests", isDirectory: true)
    }

    static func prepare() throws {
        guard let directory else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
    }

    static func submit(_ request: WidgetRequest, at directory: URL) throws {
        guard request.valid() else { throw CocoaError(.fileWriteInvalidFileName) }
        let path = directory.appendingPathComponent(request.id.uuidString + ".request")
        try JSONEncoder().encode(request).write(to: path, options: .atomic)
    }

    static func acknowledge(_ request: WidgetRequest, message: String, at directory: URL) throws {
        let path = directory.appendingPathComponent(request.id.uuidString + ".ack")
        try JSONEncoder().encode(WidgetAcknowledgement(id: request.id, message: message)).write(to: path, options: .atomic)
    }

    static func acknowledgement(_ request: WidgetRequest, at directory: URL) -> WidgetAcknowledgement? {
        let url = directory.appendingPathComponent(request.id.uuidString + ".ack")
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true, (values.fileSize ?? Int.max) <= 4096,
              let data = try? Data(contentsOf: url),
              let ack = try? JSONDecoder().decode(WidgetAcknowledgement.self, from: data),
              ack.id == request.id else { return nil }
        return ack
    }

    // Read and remove a request once. Expired, malformed and foreign files never execute.
    static func take(at directory: URL, now: Date = .now) -> [WidgetRequest] {
        let fm = FileManager.default
        let paths = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey])) ?? []
        var result: [WidgetRequest] = []
        for url in paths {
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]),
                  values.isRegularFile == true else { continue }
            if url.pathExtension == "ack" {
                if let date = values.contentModificationDate, now.timeIntervalSince(date) > 60 {
                    try? fm.removeItem(at: url)
                }
                continue
            }
            guard url.pathExtension == "request" else { continue }
            let data = (values.fileSize ?? Int.max) <= 4096 ? try? Data(contentsOf: url) : nil
            guard (try? fm.removeItem(at: url)) != nil else { continue }
            guard let data, let request = try? JSONDecoder().decode(WidgetRequest.self, from: data),
                  url.deletingPathExtension().lastPathComponent == request.id.uuidString,
                  request.valid(at: now) else { continue }
            result.append(request)
        }
        return result.sorted { $0.date < $1.date }
    }
}
