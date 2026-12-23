import SwiftUI
import WidgetKit

@MainActor
final class Monitor: ObservableObject {
    @Published var machines: [VM] = []
    @Published private(set) var language = L10n.current

    func setLanguage(_ language: AppLanguage) {
        guard self.language != language else { return }
        UserDefaults.standard.set(language.rawValue, forKey: L10n.preferenceKey)
        self.language = language
        updateWidget()
    }
    @Published var loading = true
    @Published var listError: String?
    @Published var actionError: String?
    @Published private(set) var maintenance: String?
    @Published private(set) var maintenanceResult: String?

    func manage(_ label: String, onSuccess: (() -> Void)? = nil, operation: @escaping @Sendable () throws -> Void) {
        guard maintenance == nil, pending.isEmpty, listError == nil else { return }
        maintenance = label
        maintenanceResult = nil
        actionError = nil
        Task {
            do {
                try await Tart.blocking { try operation() }
                onSuccess?()
                maintenanceResult = L10n.format("Готово: %@", label)
            } catch {
                maintenanceResult = error.localizedDescription
            }
            await refresh()
            maintenance = nil
        }
    }
    @Published var pending: [String: Bool] = [:]
    @Published private(set) var profiles: [String: LaunchProfile] = [:]

    func profile(for name: String) -> LaunchProfile { profiles[name] ?? LaunchProfile() }

    func saveProfile(_ profile: LaunchProfile, for name: String) {
        profiles[name] = profile
        if let data = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(data, forKey: "launchProfiles")
        }
    }
    private var refreshing = false
    private var launches: [String: UUID] = [:]

    static let shared = Monitor()
    @Published private(set) var storageError = false
    private var last: Snapshot?
    private var checked = Date.distantPast

    func updateWidget() {
        // An explicit refresh must write a fresh timestamp and request a reload.
        last = nil
        publish()
    }

    private var confirmingStop = false

    func confirmStop(name: String, force: Bool = false) async -> Bool {
        guard !confirmingStop, maintenance == nil, pending[name] == nil,
              machines.contains(where: { $0.name == name && $0.running }) else { return false }
        confirmingStop = true
        defer { confirmingStop = false }
        let alert = NSAlert()
        alert.messageText = force ? L10n.format("Принудительно выключить «%@»?", name) : L10n.format("Остановить «%@»?", name)
        alert.informativeText = force
            ? L10n.text("Это аналог отключения питания. Несохранённые данные могут быть потеряны.")
            : L10n.text("Будет запрошено штатное завершение через Tart Guest Agent. Сохраните изменения.")
        alert.addButton(withTitle: L10n.text("Отмена"))
        alert.addButton(withTitle: force ? L10n.text("Аварийный стоп") : L10n.text("Остановить")).hasDestructiveAction = true
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertSecondButtonReturn else { return false }
        await refresh()
        guard let vm = machines.first(where: { $0.name == name }), vm.running,
              pending[name] == nil, listError == nil, maintenance == nil else { return false }
        toggle(vm, forceStop: force)
        return true
    }

    func canSuspend(_ vm: VM) -> Bool {
        maintenance == nil && listError == nil && pending[vm.name] == nil && TartPower.canSuspend(vm: vm)
    }

    func canResume(_ vm: VM) -> Bool {
        maintenance == nil && listError == nil && pending[vm.name] == nil && TartPower.canResume(vm: vm)
    }

    func suspendVM(_ name: String) async {
        await refresh()
        guard let vm = machines.first(where: { $0.name == name }), canSuspend(vm) else { return }
        let alert = NSAlert()
        alert.messageText = L10n.format("Приостановить «%@»?", name)
        alert.informativeText = L10n.text("Текущая работа ВМ будет приостановлена. Состояние сохранится на диске.")
        alert.addButton(withTitle: L10n.text("Отмена"))
        alert.addButton(withTitle: L10n.text("Приостановить"))
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        await refresh()
        guard let current = machines.first(where: { $0.name == name }), canSuspend(current) else { return }
        manage(L10n.format("Приостановка %@", name)) { try TartPower.suspend(name: name) }
    }

    func openScreen(_ name: String) async {
        await refresh(forceIP: true)
        guard listError == nil, maintenance == nil, pending[name] == nil,
              machines.contains(where: { $0.name == name && $0.running }) else { return }
        do {
            let url = try await Tart.blocking { try ScreenSharing.connectionURL(name: name) }
            guard machines.contains(where: { $0.name == name && $0.running }), pending[name] == nil else { return }
            try await ScreenSharing.open(url: url)
        } catch { actionError = error.localizedDescription }
    }

    private func handleWidgetRequest(_ request: WidgetRequest, directory: URL) async {
        var message = L10n.text("Статус обновлён")
        await refresh(forceIP: request.action == .refresh)
        if request.action != .refresh {
            guard request.valid(), listError == nil, maintenance == nil,
                  let vm = machines.first(where: { $0.name == request.name }),
                  pending[vm.name] == nil else {
                try? WidgetMailbox.acknowledge(request, message: L10n.text("Команда недоступна; обновите статус."), at: directory)
                return
            }
            let start = request.action == .start || request.action == .gui
            if vm.running == start {
                message = L10n.text("ВМ уже в нужном состоянии.")
            } else if start {
                if vm.state.lowercased() == "suspended" && !canResume(vm) {
                    message = L10n.text("Возобновление недоступно: параметры запуска неизвестны.")
                } else {
                    toggle(vm, graphics: request.action == .gui)
                    message = L10n.text("Запуск запрошен.")
                }
            } else {
                message = await confirmStop(name: vm.name) ? L10n.text("Остановка запрошена.") : L10n.text("Отменено или недоступно.")
            }
        } else if listError != nil {
            message = L10n.text("Tart недоступен.")
        }
        updateWidget()
        try? WidgetMailbox.acknowledge(request, message: message, at: directory)
    }

    private func publish() {
        let state = Snapshot(date: checked, machines: machines, pending: pending, failed: listError != nil, language: language)
        let changed = last?.machines != machines || last?.pending != pending || last?.failed != state.failed || last?.language != state.language
        guard changed || checked.timeIntervalSince(last?.date ?? .distantPast) >= 60 else { return }
        guard let url = Snapshot.url else { storageError = true; return }
        do {
            if Bundle.main.object(forInfoDictionaryKey: "TartLocalSnapshot") as? String == "YES" {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700])
            }
            try WidgetMailbox.prepare()
            try JSONEncoder().encode(state).write(to: url, options: .atomic)
            storageError = false
            last = state
            if changed { WidgetCenter.shared.reloadTimelines(ofKind: Snapshot.kind) }
        } catch { storageError = true }
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: "launchProfiles"),
           let stored = try? JSONDecoder().decode([String: LaunchProfile].self, from: data) {
            profiles = stored
        }
        Task {
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(for: .seconds(5))
            }
        }
        Task {
            while !Task.isCancelled {
                if let directory = WidgetMailbox.directory {
                    let requests = (try? await Tart.blocking { WidgetMailbox.take(at: directory) }) ?? []
                    for request in requests {
                        guard request.valid() else { continue }
                        await handleWidgetRequest(request, directory: directory)
                    }
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func refresh(forceIP: Bool = false) async {
        if refreshing {
            while refreshing && !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
            }
            return
        }
        refreshing = true
        defer { refreshing = false; if loading { loading = false }; checked = Date(); publish() }
        do {
            let newMachines = try await Tart.blocking { try Tart.list(forceIP: forceIP) }
            if machines != newMachines { machines = newMachines }
            if listError != nil { listError = nil }
            for vm in machines where vm.running && pending[vm.name] == true {
                pending[vm.name] = nil
            }
        } catch {
            if listError != error.localizedDescription { listError = error.localizedDescription }
        }
    }

    func toggle(_ vm: VM, graphics: Bool = false, forceStop: Bool = false) {
        let name = vm.name
        guard maintenance == nil, pending[name] == nil, listError == nil,
              machines.contains(where: { $0.name == name && $0.running == vm.running }) else { return }
        let start = !vm.running
        let suspended = vm.state.lowercased() == "suspended"
        if start && suspended && !canResume(vm) {
            actionError = L10n.text("Возобновление недоступно: параметры запуска неизвестны.")
            return
        }
        guard !start || suspended || vm.state.lowercased() == "stopped" else { return }
        let profile = profile(for: name)
        let token = UUID()
        if start { launches[name] = token }
        pending[name] = start
        publish()
        actionError = nil
        Task {
            do {
                try await Tart.blocking {
                    if start {
                        if suspended { try TartPower.resume(name: name) }
                        else { try TartPower.launch(name: name, profile: profile, graphics: graphics) }
                    } else { try Tart.setRunning(false, name: name, forceStop: forceStop) }
                }
            } catch {
                actionError = "\(name) — \(error.localizedDescription)"
            }
            if start && launches[name] != token { return }
            if start { launches[name] = nil }
            await refresh()
            if pending[name] == start { pending[name] = nil; publish() }
        }
    }
}
