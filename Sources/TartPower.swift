import Foundation
import CryptoKit
import Darwin

/// Opt-in suspension for only our own, compatible Tart launches. No direct power-off,
/// automatic retries, or editing/deleting Tart's saved-state files.
enum TartPower {
    struct FileStamp: Codable, Equatable {
        let device: UInt64
        let inode: UInt64
        let size: UInt64
        let created: Date
        let modified: Date
        static func read(_ url: URL) throws -> FileStamp {
            let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attrs[.type] as? FileAttributeType == .typeRegular,
                  let device = (attrs[.systemNumber] as? NSNumber)?.uint64Value,
                  let inode = (attrs[.systemFileNumber] as? NSNumber)?.uint64Value,
                  let size = (attrs[.size] as? NSNumber)?.uint64Value,
                  let created = attrs[.creationDate] as? Date,
                  let modified = attrs[.modificationDate] as? Date else {
                throw unavailable()
            }
            return FileStamp(device: device, inode: inode, size: size, created: created, modified: modified)
        }
    }

    struct Birth: Codable, Equatable {
        let pid: Int32
        let seconds: UInt64
        let microseconds: UInt64
        static func read(_ pid: Int32) -> Birth? {
            guard pid > 0 else { return nil }
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size,
                  info.pbi_pid == UInt32(pid) else { return nil }
            return Birth(pid: pid, seconds: info.pbi_start_tvsec, microseconds: info.pbi_start_tvusec)
        }
    }

    struct Configuration: Codable, Equatable {
        let path: String
        let config: FileStamp
        let digest: String
        let memory: UInt64
        let macOS: Bool
        static func read(_ directory: URL) throws -> Configuration {
            let url = directory.appendingPathComponent("config.json")
            let stamp = try FileStamp.read(url)
            guard stamp.size > 0 && stamp.size <= 1_048_576 else { throw unavailable() }
            let bytes = try Data(contentsOf: url)
            struct Specs: Decodable {
                let os: String?
                let arch: String?
                let memorySize: UInt64
            }
            let spec = try JSONDecoder().decode(Specs.self, from: bytes)
            guard try FileStamp.read(url) == stamp else { throw unavailable() }
            let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            return Configuration(path: directory.resolvingSymlinksInPath().path, config: stamp,
                                 digest: digest, memory: spec.memorySize,
                                 macOS: (spec.os ?? "darwin") == "darwin" && (spec.arch ?? "arm64") == "arm64")
        }
    }

    struct Record: Codable, Equatable {
        var token = UUID()
        let configuration: Configuration
        let arguments: [String]
        let birth: Birth
        var suspending = false
        var snapshot: FileStamp?
        var since: Date
    }

    private static let recordLock = NSLock()
    private static let recordKey = "tartStatus.suspendableLaunchRecords.v1"
    // A snapshot must be confirmed by the actual child's successful exit, not
    // merely a file created by Tart. After a manager restart the old child's
    // exit status cannot be recovered, so do not suspend it via this UI.
    private static var observedTokens = Set<UUID>()

    private static func observe(_ token: UUID, active: Bool) {
        recordLock.lock(); defer { recordLock.unlock() }
        if active { observedTokens.insert(token) } else { observedTokens.remove(token) }
    }

    private static func observes(_ token: UUID) -> Bool {
        recordLock.lock(); defer { recordLock.unlock() }
        return observedTokens.contains(token)
    }
    private static func readRecords() -> [String: Record] {
        let bytes = UserDefaults.standard.data(forKey: recordKey)
        return bytes.flatMap { try? JSONDecoder().decode([String: Record].self, from: $0) } ?? [:]
    }
    private static func record(_ name: String) -> Record? {
        recordLock.lock(); defer { recordLock.unlock() }
        return readRecords()[name]
    }
    private static func updateRecord(_ name: String, expected: UUID? = nil, _ record: Record?) {
        recordLock.lock(); defer { recordLock.unlock() }
        var all = readRecords()
        guard expected == nil || all[name]?.token == expected else { return }
        all[name] = record
        if let bytes = try? JSONEncoder().encode(all) { UserDefaults.standard.set(bytes, forKey: recordKey) }
    }

    private static func unavailable() -> Tart.Failure {
        Tart.Failure(message: L10n.text("Нельзя безопасно подтвердить параметры сохранения ВМ."))
    }

    static func directory(name: String, home: URL? = nil) throws -> URL {
        guard !name.isEmpty, !name.hasPrefix("-"), !name.contains("/"),
              name != ".", name != "..", !name.contains("\0") else { throw unavailable() }
        let base = home ?? ProcessInfo.processInfo.environment["TART_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".tart")
        return base.appendingPathComponent("vms", isDirectory: true).appendingPathComponent(name, isDirectory: true)
    }

    private static func stateURL(_ directory: URL) -> URL { directory.appendingPathComponent("state.vzvmsave") }
    private static func activeVM(_ name: String) throws -> VM {
        guard let vm = try Tart.list(includeIP: false).first(where: { $0.name == name }) else { throw unavailable() }
        return vm
    }

    /// Match the actual process that owns Tart's config.json PID lock, not pgrep
    /// output. F_GETLK is a query only; we never take or release Tart's lock.
    static func lockPID(_ directory: URL) throws -> Int32 {
        let path = directory.appendingPathComponent("config.json").path
        let fd = Darwin.open(path, O_RDONLY | O_NOFOLLOW)
        guard fd >= 0 else { throw unavailable() }
        defer { Darwin.close(fd) }
        var lock = flock(l_start: 0, l_len: 0, l_pid: 0, l_type: Int16(F_RDLCK), l_whence: Int16(SEEK_SET))
        guard fcntl(fd, F_GETLK, &lock) == 0 else { throw unavailable() }
        return lock.l_type == Int16(F_UNLCK) ? 0 : lock.l_pid
    }

    /// Whitelist the only launch shape supported by the first version.
    /// Headless avoids auto-suspend when a Tart GUI window is closed.
    static func supportedArguments(_ arguments: [String], name: String) -> Bool {
        guard arguments.first == "run", arguments.last == name,
              arguments.count == 4 else { return false }
        return Set(arguments.dropFirst().dropLast()) == Set(["--suspendable", "--no-graphics"])
    }

    private static func verifiedRunning(_ name: String, _ record: Record, _ directory: URL) -> Bool {
        guard record.snapshot == nil, !record.suspending, observes(record.token),
              supportedArguments(record.arguments, name: name),
              (try? Configuration.read(directory)) == record.configuration,
              (try? lockPID(directory)) == record.birth.pid,
              Birth.read(record.birth.pid) == record.birth,
              !FileManager.default.fileExists(atPath: stateURL(directory).path) else { return false }
        return true
    }

    static func validSnapshot(_ stamp: FileStamp, record: Record) -> Bool {
        stamp.size > 0 && stamp.modified >= record.since
    }

    private static func verifiedSnapshot(_ name: String, _ record: Record, _ directory: URL) -> Bool {
        guard let expected = record.snapshot, validSnapshot(expected, record: record),
              supportedArguments(record.arguments, name: name),
              (try? Configuration.read(directory)) == record.configuration,
              (try? lockPID(directory)) == 0,
              (try? FileStamp.read(stateURL(directory))) == expected else { return false }
        return true
    }

    /// These are only availability hints. The mutating methods always refresh
    /// and repeat every guard; no process launching or CLI from the menu.
    static func canSuspend(vm: VM) -> Bool {
        guard vm.running, vm.state.lowercased() == "running",
              let record = record(vm.name), let directory = try? directory(name: vm.name) else { return false }
        return verifiedRunning(vm.name, record, directory)
    }

    static func canResume(vm: VM) -> Bool {
        guard !vm.running, vm.state.lowercased() == "suspended",
              let record = record(vm.name), let directory = try? directory(name: vm.name) else { return false }
        return verifiedSnapshot(vm.name, record, directory)
    }

    private static func executable() throws -> URL {
        guard let path = ["/opt/homebrew/bin/tart", "/usr/local/bin/tart"]
            .first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw Tart.Failure(message: L10n.text("Tart не найден. Проверьте установку Homebrew."))
        }
        return URL(fileURLWithPath: path)
    }

    static func launch(name: String, profile: LaunchProfile, graphics: Bool) throws {
        let vm = try activeVM(name)
        let directory = try directory(name: name)
        guard !vm.running, vm.state.lowercased() == "stopped",
              !FileManager.default.fileExists(atPath: stateURL(directory).path) else {
            throw Tart.Failure(message: L10n.text("Запуск возможен только для полностью остановленной ВМ."))
        }
        if !profile.suspendable {
            updateRecord(name, nil)
            // Keep the established persistent child / discard-output run path.
            try Tart.setRunning(true, name: name, graphics: graphics, profile: profile)
            return
        }
        guard !graphics else {
            throw Tart.Failure(message: L10n.text("Режим сна пока доступен только при запуске без окна. Используйте «Подключиться к экрану»."))
        }
        let arguments = try profile.arguments(name: name, graphics: false)
        let config = try Configuration.read(directory)
        guard config.macOS, supportedArguments(arguments, name: name), try lockPID(directory) == 0 else {
            throw Tart.Failure(message: L10n.text("Режим сна поддерживает только macOS ВМ без общих папок и с NAT."))
        }
        try launchRecorded(name, arguments: arguments, configuration: config, previous: nil)
    }

    static func resume(name: String) throws {
        let vm = try activeVM(name)
        let directory = try directory(name: name)
        guard canResume(vm: vm), let saved = record(name),
              verifiedSnapshot(name, saved, directory) else {
            throw Tart.Failure(message: L10n.text("Возобновление недоступно: параметры сохранённого состояния не подтверждены."))
        }
        // Never rebuild arguments from the current editable LaunchProfile.
        // Tart restores state.vzvmsave automatically and consumes it only in its own run path.
        try launchRecorded(name, arguments: saved.arguments, configuration: saved.configuration, previous: saved)
    }

    private static func launchRecorded(_ name: String, arguments: [String],
                                       configuration: Configuration, previous: Record?) throws {
        let directory = try directory(name: name)
        guard configuration == (try Configuration.read(directory)), try lockPID(directory) == 0,
              supportedArguments(arguments, name: name) else { throw unavailable() }
        if let previous {
            guard record(name)?.token == previous.token, verifiedSnapshot(name, previous, directory) else { throw unavailable() }
        } else {
            guard !FileManager.default.fileExists(atPath: stateURL(directory).path) else { throw unavailable() }
        }
        let process = Process()
        process.executableURL = try executable()
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let since = Date()
        try process.run()
        // Record only an actual process we spawned ourselves. If metadata is
        // unavailable, never terminate it; suspend will simply be unavailable.
        let birth = Birth.read(process.processIdentifier)
        var own: Record?
        if let birth {
            let fresh = Record(configuration: configuration, arguments: arguments, birth: birth,
                               since: since)
            updateRecord(name, fresh)
            observe(fresh.token, active: true)
            own = fresh
        }
        defer { if let own { observe(own.token, active: false) } }
        process.waitUntilExit()
        if let own {
            // Explicit suspension is confirmed by our own suspend() path; if the
            // process exited successfully with a verified snapshot, retain it.
            if process.terminationStatus == 0,
               let current = record(name), current.token == own.token, current.suspending,
               let stamp = try? FileStamp.read(stateURL(directory)),
               validSnapshot(stamp, record: current),
               (try? lockPID(directory)) == 0,
               (try? Configuration.read(directory)) == configuration {
                var finished = current
                finished.snapshot = stamp; finished.suspending = false
                updateRecord(name, expected: own.token, finished)
            } else if let previous, verifiedSnapshot(name, previous, directory) {
                // Resume failed before consuming the snapshot; preserve the old record.
                updateRecord(name, expected: own.token, previous)
            } else if !FileManager.default.fileExists(atPath: stateURL(directory).path) {
                updateRecord(name, expected: own.token, nil)
            }
        }
        guard process.terminationStatus == 0 else {
            throw Tart.Failure(message: L10n.format("Tart завершился с кодом %@. Для подробного журнала повторите команду в терминале.", String(process.terminationStatus)))
        }
    }

    static func compatibleGuestVersion(_ value: String) -> Bool {
        value.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".").first
            .flatMap { Int($0) }.map { $0 >= 14 } ?? false
    }

    static func suspend(name: String) throws {
        let vm = try activeVM(name)
        let directory = try directory(name: name)
        guard canSuspend(vm: vm), let original = record(name),
              verifiedRunning(name, original, directory) else {
            throw Tart.Failure(message: L10n.text("Сон недоступен: ВМ не была запущена TartStatus в подтверждённом режиме сна."))
        }
        let executable = try executable()
        // A stopped config doesn't contain guestOS version. Read it from the
        // running VM through the guest agent. No credentials or host settings.
        let version: Data
        do {
            version = try ProcessRunner.run(executable: executable,
                arguments: ["exec", name, "/usr/bin/sw_vers", "-productVersion"],
                captureOutput: true, timeout: 10)
        } catch {
            throw Tart.Failure(message: L10n.text("Не удалось подтвердить macOS 14+ гостя через Tart Guest Agent."))
        }
        guard compatibleGuestVersion(String(decoding: version, as: UTF8.self)) else {
            throw Tart.Failure(message: L10n.text("Не удалось подтвердить macOS 14+ гостя через Tart Guest Agent."))
        }
        let available = try directory.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity
        let margin: UInt64 = 1_073_741_824
        guard let available, available >= 0, original.configuration.memory <= UInt64.max - margin,
              UInt64(available) >= original.configuration.memory + margin else {
            throw Tart.Failure(message: L10n.text("Недостаточно свободного места для сохранения памяти ВМ."))
        }
        guard let current = record(name), current.token == original.token,
              verifiedRunning(name, current, directory) else { throw unavailable() }
        var marked = current
        marked.suspending = true
        marked.since = Date()
        updateRecord(name, expected: current.token, marked)
        // The supported Tart command sends SIGUSR1; its exit alone is not proof
        // of a completed save. Never retry automatically or send an extra signal.
        _ = try ProcessRunner.run(executable: executable, arguments: ["suspend", name],
                                  captureOutput: true, timeout: nil)
        let end = Date().addingTimeInterval(180)
        while Date() < end {
            if let saved = record(name), saved.token == marked.token,
               verifiedSnapshot(name, saved, directory),
               let actual = try? activeVM(name), !actual.running, actual.state.lowercased() == "suspended" {
                return
            }
            // The owner's process wait is the only authority that can mark a
            // snapshot verified. A partial file after failed save is not enough.
            if !observes(marked.token) {
                if let saved = record(name), saved.token == marked.token,
                   verifiedSnapshot(name, saved, directory) { Thread.sleep(forTimeInterval: 1); continue }
                throw Tart.Failure(message: L10n.text("Tart завершил работу без подтверждённого сохранённого состояния."))
            }
            Thread.sleep(forTimeInterval: 1)
        }
        throw Tart.Failure(message: L10n.text("Сохранение состояния ещё не подтверждено. Не повторяйте команду до проверки."))
    }
}
