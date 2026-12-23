import Foundation

@main
struct LaunchProfileTests {
    static func main() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("TartStatus Test " + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let share = FolderShare(name: "SharedProject", path: folder.path)
        let profile = LaunchProfile(folders: [share])
        let headless = try profile.arguments(name: "example-vm", graphics: false)
        let gui = try profile.arguments(name: "example-vm", graphics: true)
        precondition(headless == ["run", "--no-graphics", "--dir=SharedProject:\(folder.path):ro", "example-vm"])
        precondition(gui == ["run", "--dir=SharedProject:\(folder.path):ro", "example-vm"])
        var writable = share
        writable.readOnly = false
        let args = try LaunchProfile(folders: [writable]).arguments(name: "example-vm", graphics: false)
        precondition(args[2] == "--dir=SharedProject:\(folder.path)")
        func rejects(_ action: () throws -> [String]) {
            do { _ = try action(); fatalError("Expected validation failure") }
            catch {}
        }
        rejects { try LaunchProfile(folders: [share, share]).arguments(name: "vm", graphics: false) }
        rejects { try profile.arguments(name: "--help", graphics: false) }
        rejects { try LaunchProfile(folders: [FolderShare(name: "bad:alias", path: folder.path)]).arguments(name: "vm", graphics: false) }
        rejects { try LaunchProfile(folders: [FolderShare(name: "missing", path: folder.appendingPathComponent("missing").path)]).arguments(name: "vm", graphics: false) }
        let data = try JSONEncoder().encode(profile)
        let restored = try JSONDecoder().decode(LaunchProfile.self, from: data)
        precondition(restored == profile)
        print("PASS: headless, GUI, read/write, spaces, duplicate names, invalid arguments, missing directory and JSON round-trip")
    }
}
