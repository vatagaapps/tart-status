import Foundation

enum Tart {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private struct Specs: Decodable {
        let cpuCount: Int
        let memorySize: UInt64
    }

    // Avoid blocking the Swift concurrency executor for an entire VM lifetime.
    static func blocking<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(with: Result { try work() })
            }
        }
    }

    private static let ipLock = NSLock()
    private static var ipCache: [String: (Date, String?)] = [:]
    private static func cachedIP(_ name: String, force: Bool) -> String? {
        ipLock.lock()
        let cached = ipCache[name]
        ipLock.unlock()
        if !force, let cached, Date().timeIntervalSince(cached.0) < (cached.1 == nil ? 10 : 30) { return cached.1 }
        func address(_ args: [String]) -> String? {
            guard let data = try? execute(args) else { return nil }
            let value = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : value
        }
        // Bridged VMs may not appear in the default DHCP lease lookup.
        let ip = address(["ip", name]) ?? address(["ip", "--resolver=arp", name])
        ipLock.lock(); ipCache[name] = (Date(), ip); ipLock.unlock()
        return ip
    }

    static func list(includeIP: Bool = true, forceIP: Bool = false) throws -> [VM] {
        let data = try execute(["list", "--source", "local", "--format", "json"])
        let machines = try JSONDecoder().decode([VM].self, from: data)
        let alive = Set(machines.filter(\.running).map(\.name))
        ipLock.lock()
        ipCache = ipCache.filter { alive.contains($0.key) }
        ipLock.unlock()
        return machines.map { machine in
                var vm = machine
                guard !vm.name.hasPrefix("-"), !vm.name.contains("/"),
                      vm.name != ".", vm.name != ".." else { return vm }
                let home = ProcessInfo.processInfo.environment["TART_HOME"]
                    .map { URL(fileURLWithPath: $0) }
                    ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".tart")
                let config = home.appendingPathComponent("vms/\(vm.name)/config.json")
                if let data = try? Data(contentsOf: config),
                   let specs = try? JSONDecoder().decode(Specs.self, from: data) {
                    vm.cpu = specs.cpuCount
                    vm.memory = specs.memorySize
                }
                if vm.running && includeIP { vm.ip = cachedIP(vm.name, force: forceIP) }
                return vm
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func setRunning(_ running: Bool, name: String, graphics: Bool = false, profile: LaunchProfile = LaunchProfile(), forceStop: Bool = false) throws {
        guard !name.hasPrefix("-") else {
            throw Failure(message: L10n.text("Имя ВМ не должно начинаться с дефиса."))
        }
        // tart run stays alive until the guest shuts down.
        if running {
            _ = try execute(profile.arguments(name: name, graphics: graphics))
        } else {
            guard let vm = try list(includeIP: false).first(where: { $0.name == name }), vm.running else {
                throw Failure(message: L10n.text("ВМ не работает. Сохранённое состояние не затронуто."))
            }
            if forceStop {
                _ = try execute(["stop", name])
                return
            }
            // Never automatically fall back to a hard power-off.
            var shutdownError: Error?
            do { _ = try execute(["exec", name, "/usr/bin/sudo", "-n", "/sbin/shutdown", "-h", "now"]) }
            catch { shutdownError = error }
            for _ in 0..<10 {
                if let machines = try? list(includeIP: false), !machines.contains(where: { $0.name == name && $0.running }) { return }
                Thread.sleep(forTimeInterval: 1)
            }
            if let shutdownError {
                throw Failure(message: L10n.format("Не удалось подтвердить штатное завершение. Завершите работу внутри ВМ. %@", shutdownError.localizedDescription))
            }
            throw Failure(message: L10n.text("Гость ещё завершает работу; проверьте статус."))
        }
    }

    private static func validateName(_ name: String) throws {
        guard !name.isEmpty, name.count <= 100, !name.hasPrefix("-"),
              name != ".", name != "..",
              name.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_.")).contains($0) }) else {
            throw Failure(message: L10n.text("Имя: буквы, цифры, дефис, точка или подчёркивание."))
        }
    }

    private static func ensureNew(_ name: String) throws {
        try validateName(name)
        let home = ProcessInfo.processInfo.environment["TART_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".tart")
        guard !FileManager.default.fileExists(atPath: home.appendingPathComponent("vms/\(name)").path),
              try !list(includeIP: false).contains(where: { $0.name == name }) else {
            throw Failure(message: L10n.text("ВМ с таким именем уже существует."))
        }
    }

    static func clone(source: String, name: String, local: Bool) throws {
        try ensureNew(name)
        guard !source.isEmpty, !source.hasPrefix("-") else { throw Failure(message: L10n.text("Укажите источник.")) }
        if local {
            guard let vm = try list(includeIP: false).first(where: { $0.name == source }),
                  vm.state.lowercased() == "stopped", !vm.running else {
                throw Failure(message: L10n.text("Перед клонированием остановите исходную ВМ."))
            }
        } else {
            guard source.contains("/"), !source.contains("://"),
                  !source.contains(where: { $0.isWhitespace }) else {
                throw Failure(message: L10n.text("Укажите OCI-образ: реестр/организация/образ:тег."))
            }
        }
        _ = try execute(["clone", source, name], preventPruning: true)
    }

    static func create(name: String, ipsw: String, disk: Int) throws {
        try ensureNew(name)
        guard (50...4000).contains(disk),
              ipsw == "latest" || (ipsw.hasPrefix("/") && ipsw.hasSuffix(".ipsw") && FileManager.default.fileExists(atPath: ipsw)) else {
            throw Failure(message: L10n.text("Выберите файл IPSW или последнюю систему; диск 50–4000 ГБ."))
        }
        _ = try execute(["create", name, "--from-ipsw", ipsw, "--disk-size", String(disk)], preventPruning: true)
    }

    static func configure(name: String, cpu: Int, memory: Int, disk: Int?) throws {
        try validateName(name)
        guard let vm = try list(includeIP: false).first(where: { $0.name == name }),
              !vm.running, vm.state.lowercased() == "stopped" else {
            throw Failure(message: L10n.text("Для изменения ресурсов полностью остановите ВМ."))
        }
        let host = ProcessInfo.processInfo
        guard (1...host.processorCount).contains(cpu),
              memory >= 1024, UInt64(memory) <= host.physicalMemory / 1048576 else {
            throw Failure(message: L10n.text("Ресурсы превышают возможности хоста."))
        }
        if let disk {
            guard let old = vm.disk, disk > old, disk <= 4000 else {
                throw Failure(message: L10n.text("Размер диска можно только увеличить; текущий размер должен быть известен."))
            }
        }
        if vm.cpu != cpu || vm.memory != UInt64(memory) * 1048576 {
            _ = try execute(["set", name, "--cpu", String(cpu), "--memory", String(memory)])
        }
        if let disk {
            do { _ = try execute(["set", name, "--disk-size", String(disk)]) }
            catch { throw Failure(message: L10n.format("Размер диска не изменён. CPU/RAM могли быть применены: %@", error.localizedDescription)) }
        }
    }

    private static func execute(_ arguments: [String], preventPruning: Bool = false) throws -> Data {
        let files = FileManager.default
        let paths = ["/opt/homebrew/bin/tart", "/usr/local/bin/tart"]
        guard let path = paths.first(where: { files.isExecutableFile(atPath: $0) }) else {
            throw Failure(message: L10n.text("Tart не найден. Проверьте установку Homebrew."))
        }
        var environment: [String: String]?
        if preventPruning {
            var env = ProcessInfo.processInfo.environment
            env["TART_NO_AUTO_PRUNE"] = "1"
            environment = env
        }
        let readOnly = arguments.first == "list" || arguments.first == "ip"
        let timeout: TimeInterval? = arguments.first == "ip" ? 3 : arguments.first == "list" ? 12 : nil
        return try ProcessRunner.run(executable: URL(fileURLWithPath: path), arguments: arguments,
                                     environment: environment, captureOutput: readOnly, timeout: timeout,
                                     persistentChild: arguments.first == "run")
    }
}
