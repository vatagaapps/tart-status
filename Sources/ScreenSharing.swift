import AppKit
import Foundation
import Darwin

/// Connect to a VM's existing guest Screen Sharing service. No port forwarding,
/// startup flag changes, password handling, or changes to guest preferences.
enum ScreenSharing {
    static func localURL(ip: String) -> URL? {
        var ipv4 = in_addr()
        if inet_pton(AF_INET, ip, &ipv4) == 1 {
            let address = UInt32(bigEndian: ipv4.s_addr)
            let a = address >> 24, b = (address >> 16) & 255
            // Private RFC1918 and link-local addresses; never send a local
            // Screen Sharing request to a public IP or hostname.
            guard a == 10 || (a == 172 && (16...31).contains(b))
                || (a == 192 && b == 168) || (a == 169 && b == 254) else { return nil }
            return URL(string: "vnc://\(ip):5900")
        }
        var ipv6 = in6_addr()
        if inet_pton(AF_INET6, ip, &ipv6) == 1 {
            let bytes = withUnsafeBytes(of: ipv6) { Array($0) }
            // ULA; link-local needs an interface scope, which is intentionally
            // not guessed for the user's host.
            guard let first = bytes.first, first & 0xFE == 0xFC else { return nil }
            return URL(string: "vnc://[\(ip)]:5900")
        }
        return nil
    }

    static func connectionURL(name: String) throws -> URL {
        let machines = try Tart.list(forceIP: true)
        guard let vm = machines.first(where: { $0.name == name }), vm.running,
              vm.state.lowercased() == "running", let ip = vm.ip,
              let url = localURL(ip: ip) else {
            throw Tart.Failure(message: L10n.text("Подключение недоступно: работающая ВМ не имеет подтверждённого локального IP."))
        }
        return url
    }

    @MainActor
    static func open(url: URL) async throws {
        guard url.scheme == "vnc", let host = url.host,
              let validated = localURL(ip: host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))),
              validated == url else {
            throw Tart.Failure(message: L10n.text("Некорректный адрес Screen Sharing."))
        }
        let candidates = [
            "/System/Applications/Utilities/Screen Sharing.app",
            "/System/Library/CoreServices/Applications/Screen Sharing.app",
        ]
        guard let app = candidates.first(where: { FileManager.default.fileExists(atPath: $0) }) else {
            throw Tart.Failure(message: L10n.text("Приложение Screen Sharing не найдено."))
        }
        let config = NSWorkspace.OpenConfiguration()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            NSWorkspace.shared.open([url], withApplicationAt: URL(fileURLWithPath: app), configuration: config) { _, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: ()) }
            }
        }
    }
}
