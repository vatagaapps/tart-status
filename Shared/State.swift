import Foundation

struct VM: Codable, Identifiable, Equatable, Sendable {
    let name: String
    let running: Bool
    let state: String
    let disk: Int?
    var ip: String?
    var cpu: Int?
    var memory: UInt64?
    var id: String { name }
    enum CodingKeys: String, CodingKey {
        case name = "Name", running = "Running", state = "State", disk = "Disk"
        case ip, cpu, memory
    }

    var status: String { status(in: L10n.current) }
    func status(in language: AppLanguage) -> String {
        if running { return L10n.text("Работает", language: language) }
        switch state.lowercased() {
        case "stopped": return L10n.text("Остановлена", language: language)
        case "suspended": return L10n.text("Приостановлена", language: language)
        default: return state
        }
    }
}

struct Snapshot: Codable {
    static let kind = "TartStatusWidget"
    let date: Date
    let machines: [VM]
    let pending: [String: Bool]
    let failed: Bool
    var language: AppLanguage? = nil

    static var url: URL? {
        // Development-only local build: a scoped read-only sandbox exception
        // exposes just the snapshot directory to the widget. No developer team is required.
        if Bundle.main.object(forInfoDictionaryKey: "TartLocalSnapshot") as? String == "YES" {
            guard let pw = getpwuid(getuid()), let home = pw.pointee.pw_dir else { return nil }
            return URL(fileURLWithPath: String(cString: home), isDirectory: true)
                .appendingPathComponent("Library/Application Support/TartStatusLocal", isDirectory: true)
                .appendingPathComponent("machines.json")
        }
        guard let group = Bundle.main.object(forInfoDictionaryKey: "TartGroup") as? String else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("machines.json")
    }

    static func read() -> Snapshot? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
}
