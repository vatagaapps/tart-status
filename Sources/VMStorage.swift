import Foundation
import Darwin

enum VMStorage {
    struct Details: Sendable {
        let path: URL
        let allocated: Int64?
        let volumeFree: Int64?
        let volumeName: String?
    }

    static func home(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let path = environment["TART_HOME"], path.hasPrefix("/") {
            return URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".tart", isDirectory: true)
    }

    static func validateName(_ name: String) throws {
        guard !name.isEmpty, name.count <= 100, !name.hasPrefix("-"), name != ".", name != "..",
            name.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_.")).contains($0) }) else {
            throw Tart.Failure(message: L10n.text("Имя: буквы, цифры, дефис, точка или подчёркивание."))
        }
    }

    static func directory(_ name: String, root: URL = home()) throws -> URL {
        try validateName(name)
        return root.appendingPathComponent("vms", isDirectory: true).appendingPathComponent(name, isDirectory: true)
    }

    static func exists(_ url: URL) -> Bool {
        var info = stat()
        return url.path.withCString { lstat($0, &info) } == 0
    }

    static func details(_ name: String, root: URL = home()) throws -> Details {
        let path = try directory(name, root: root).resolvingSymlinksInPath()
        let values = try path.resourceValues(forKeys: [.isDirectoryKey, .volumeAvailableCapacityKey, .volumeNameKey])
        guard values.isDirectory == true else {
            throw Tart.Failure(message: L10n.text("Папка ВМ недоступна."))
        }
        // Report the actual allocation of local writable disk files, not guest
        // virtual size or exclusive physical extents of APFS clones.
        var allocated: Int64 = 0
        var known = false
        for filename in ["disk.img", "overlay.asif"] {
            let disk = path.appendingPathComponent(filename)
            let result = try? disk.resourceValues(forKeys: [.isRegularFileKey, .fileAllocatedSizeKey, .totalFileAllocatedSizeKey])
            guard result?.isRegularFile == true,
                  let size = result?.totalFileAllocatedSize ?? result?.fileAllocatedSize else { continue }
            allocated += Int64(size)
            known = true
        }
        return Details(path: path, allocated: known ? allocated : nil,
                       volumeFree: values.volumeAvailableCapacity.map(Int64.init), volumeName: values.volumeName)
    }

    static func validateExportDestination(_ destination: URL, root: URL = home()) throws {
        let destParent = destination.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath()
        let tartRoot = root.standardizedFileURL.resolvingSymlinksInPath().path
        guard destination.isFileURL, destination.pathExtension.lowercased() == "tvm",
              destParent.path != tartRoot, !destParent.path.hasPrefix(tartRoot + "/") else {
            throw Tart.Failure(message: L10n.text("Выберите файл .tvm вне хранилища Tart."))
        }
        guard !exists(destination) else {
            throw Tart.Failure(message: L10n.text("Такой файл уже существует. Перезапись запрещена."))
        }
    }

    static func validateArchive(_ url: URL) throws {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard url.isFileURL, url.pathExtension.lowercased() == "tvm",
              values.isRegularFile == true, (values.fileSize ?? 0) > 0 else {
            throw Tart.Failure(message: L10n.text("Выберите непустой архив .tvm."))
        }
    }

    static func preflightImport(name: String, archive: URL, root: URL, machines: [VM]) throws {
        try validateName(name)
        try validateArchive(archive)
        let destination = try directory(name, root: root)
        guard !exists(destination), !machines.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            throw Tart.Failure(message: L10n.text("ВМ с таким именем уже существует."))
        }
    }

    static func isStopped(_ vm: VM) -> Bool { !vm.running && vm.state.lowercased() == "stopped" }

    static func safeImportSupported(_ help: String) -> Bool { help.contains("--overwrite") }

    private static func execute(_ args: [String], readOnly: Bool = false) throws -> Data {
        guard let binary = ["/opt/homebrew/bin/tart", "/usr/local/bin/tart"].first(where: FileManager.default.isExecutableFile(atPath:)) else {
            throw Tart.Failure(message: L10n.text("Tart не найден. Проверьте установку Homebrew."))
        }
        var environment = ProcessInfo.processInfo.environment
        environment["TART_NO_AUTO_PRUNE"] = "1"
        return try ProcessRunner.run(executable: URL(fileURLWithPath: binary), arguments: args,
             environment: environment, captureOutput: readOnly, timeout: readOnly ? 12 : nil)
    }

    static func backup(name: String, destination: URL) throws {
        try validateName(name)
        try validateExportDestination(destination)
        guard let vm = try Tart.list(includeIP: false).first(where: { $0.name == name }), isStopped(vm) else {
            throw Tart.Failure(message: L10n.text("Для резервного копирования полностью остановите ВМ."))
        }
        // Explicit path disables Tart's own overwrite prompt. The archive is
        // first written in a private sibling directory, then exclusively moved.
        let staging = destination.deletingLastPathComponent().appendingPathComponent(".tartstatus-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: staging) }
        let archive = staging.appendingPathComponent("backup.tvm")
        _ = try execute(["export", name, archive.path])
        try validateArchive(archive)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: archive.path)
        guard let after = try Tart.list(includeIP: false).first(where: { $0.name == name }), isStopped(after) else {
            throw Tart.Failure(message: L10n.text("Состояние ВМ изменилось во время копирования. Архив не сохранён."))
        }
        try publishArchive(archive, destination: destination)
    }

    static func publishArchive(_ archive: URL, destination: URL) throws {
        // RENAME_EXCL is atomic and rejects even a concurrent file creation.
        let result = archive.path.withCString { source in
            destination.path.withCString { target in renamex_np(source, target, UInt32(RENAME_EXCL)) }
        }
        if result != 0 { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
    }

    static func restore(name: String, archive: URL) throws {
        try preflightImport(name: name, archive: archive, root: home(), machines: Tart.list(includeIP: false))
        let help = String(decoding: try execute(["import", "--help"], readOnly: true), as: UTF8.self)
        // Earlier Tart builds may replace an existing VM. Only accept versions
        // with the explicit opt-in overwrite option; never pass the flag.
        guard safeImportSupported(help) else {
            throw Tart.Failure(message: L10n.text("Версия Tart не гарантирует импорт без перезаписи. Обновите Tart."))
        }
        _ = try execute(["import", archive.path, name])
    }
}
