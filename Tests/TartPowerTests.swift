import Foundation
import Darwin

@main
struct TartPowerTests {
    static func main() throws {
        let name = "Synthetic VM"
        let valid = ["run", "--no-graphics", "--suspendable", name]
        precondition(TartPower.supportedArguments(valid, name: name))
        precondition(!TartPower.supportedArguments(["run", "--suspendable", name], name: name))
        precondition(!TartPower.supportedArguments(valid + ["--dir=SharedProject:/tmp"], name: name))
        precondition(!TartPower.supportedArguments(["run", "--no-graphics", "--net-bridged=en0", name], name: name))
        precondition(!TartPower.supportedArguments(valid, name: "other"))
        precondition(TartPower.compatibleGuestVersion("14.0\n"))
        precondition(TartPower.compatibleGuestVersion("26.6"))
        precondition(!TartPower.compatibleGuestVersion("13.9"))
        precondition(!TartPower.compatibleGuestVersion("garbage"))
        precondition(!TartPower.compatibleGuestVersion(""))
        precondition(TartPower.Birth.read(getpid())?.pid == getpid())
        precondition(TartPower.Birth.read(0) == nil)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let vmDir = try TartPower.directory(name: name, home: dir)
        try FileManager.default.createDirectory(at: vmDir, withIntermediateDirectories: true)
        let configURL = vmDir.appendingPathComponent("config.json")
        try Data("{\"os\":\"darwin\",\"arch\":\"arm64\",\"memorySize\":4294967296}".utf8).write(to: configURL)
        let config = try TartPower.Configuration.read(vmDir)
        precondition(config.macOS)
        precondition(config.memory == 4_294_967_296)
        let pid = try TartPower.lockPID(vmDir)
        precondition(pid == 0)
        do { _ = try TartPower.directory(name: "../invalid", home: dir); fatalError("Traversal accepted") }
        catch {}
        let state = vmDir.appendingPathComponent("state.vzvmsave")
        let since = Date().addingTimeInterval(-1)
        try Data("synthetic snapshot".utf8).write(to: state)
        let stamp = try TartPower.FileStamp.read(state)
        let record = TartPower.Record(configuration: config, arguments: valid,
                                     birth: TartPower.Birth.read(getpid())!, since: since)
        precondition(TartPower.validSnapshot(stamp, record: record))
        var stale = record
        stale.since = Date().addingTimeInterval(10)
        precondition(!TartPower.validSnapshot(stamp, record: stale))
        let roundTrip = try JSONDecoder().decode(TartPower.Record.self, from: JSONEncoder().encode(record))
        precondition(roundTrip == record)
        try Data("{\"os\":\"linux\",\"arch\":\"arm64\",\"memorySize\":4294967296}".utf8).write(to: configURL)
        let changed = try TartPower.Configuration.read(vmDir)
        precondition(!changed.macOS && changed != config)

        let publicOrInvalid = ["1.1.1.1", "127.0.0.1", "0.0.0.0", "224.0.0.1", "192.168.1.2/abc", "192.168.1.2@evil", "10.2.3.4:1234", "host.local", "::1", "fe80::1"]
        for bad in publicOrInvalid { precondition(ScreenSharing.localURL(ip: bad) == nil, "unsafe: \(bad)") }
        let privateIPs = ["10.1.2.3", "192.168.64.2", "172.16.5.7", "169.254.1.12", "fd00::4"]
        for ip in privateIPs { precondition(ScreenSharing.localURL(ip: ip)?.scheme == "vnc", "rejected: \(ip)") }
        print("PASS: supported launch flags, PID birth and lock, snapshot/config identity, macOS check, safe Screen Sharing URLs")
    }
}
