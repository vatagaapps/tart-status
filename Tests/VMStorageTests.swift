import Foundation

@main
struct VMStorageTests {
    static func main() throws {
        let fm = FileManager.default
        let fixture = fm.temporaryDirectory.appendingPathComponent("TartStorageTest-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: fixture, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: fixture) }
        let root = fixture.appendingPathComponent("tart", isDirectory: true)
        let path = try VMStorage.directory("test", root: root)
        try fm.createDirectory(at: path, withIntermediateDirectories: true)
        let disk = path.appendingPathComponent("disk.img")
        try Data(repeating: 0xFF, count: 8192).write(to: disk)
        precondition(VMStorage.home(environment: ["TART_HOME": root.path]).path == root.path)
        let info = try VMStorage.details("test", root: root)
        precondition(info.path.path == path.resolvingSymlinksInPath().path)
        precondition(info.allocated.map { $0 > 0 } == true)
        precondition(info.volumeFree.map { $0 > 0 } == true)

        func rejects(_ work: () throws -> Void) {
            do { try work(); fatalError("Expected validation failure") } catch {}
        }
        rejects { _ = try VMStorage.directory("../test", root: root) }
        rejects { _ = try VMStorage.directory("--help", root: root) }
        rejects { _ = try VMStorage.directory("a/b", root: root) }
        rejects { _ = try VMStorage.directory(".", root: root) }

        let existing = fixture.appendingPathComponent("existing.tvm")
        try Data("existing".utf8).write(to: existing)
        let archive = fixture.appendingPathComponent("archive.tvm")
        try Data("new archive".utf8).write(to: archive)
        rejects { try VMStorage.validateExportDestination(existing, root: root) }
        rejects { try VMStorage.validateExportDestination(path.appendingPathComponent("bad.tvm"), root: root) }
        rejects { try VMStorage.validateExportDestination(fixture.appendingPathComponent("wrong.zip"), root: root) }
        rejects { try VMStorage.publishArchive(archive, destination: existing) }
        precondition(try! Data(contentsOf: existing) == Data("existing".utf8))
        precondition(VMStorage.exists(archive))
        let new = fixture.appendingPathComponent("new.tvm")
        try VMStorage.validateExportDestination(new, root: root)
        try VMStorage.publishArchive(archive, destination: new)
        precondition(try! Data(contentsOf: new) == Data("new archive".utf8))
        precondition(!VMStorage.exists(archive))
        let broken = fixture.appendingPathComponent("broken.tvm")
        try fm.createSymbolicLink(at: broken, withDestinationURL: fixture.appendingPathComponent("missing.tvm"))
        precondition(VMStorage.exists(broken))
        rejects { try VMStorage.validateExportDestination(broken, root: root) }
        let stopped = VM(name: "test", running: false, state: "stopped", disk: 50)
        precondition(VMStorage.isStopped(stopped))
        precondition(!VMStorage.isStopped(VM(name: "test", running: false, state: "suspended", disk: 50)))
        precondition(!VMStorage.isStopped(VM(name: "test", running: true, state: "running", disk: 50)))
        rejects { try VMStorage.preflightImport(name: "test", archive: new, root: root, machines: []) }
        rejects { try VMStorage.preflightImport(name: "TEST", archive: new, root: root, machines: [stopped]) }
        try VMStorage.preflightImport(name: "fresh", archive: new, root: root, machines: [stopped])
        precondition(VMStorage.safeImportSupported("  --overwrite  overwrite an existing local VM"))
        precondition(!VMStorage.safeImportSupported("USAGE: tart import <path> <name>"))
        print("PASS: local storage measurement, path validation, no-overwrite publication, broken symlink, stopped-only gate, unique import destination, safe import version gate")
    }
}
