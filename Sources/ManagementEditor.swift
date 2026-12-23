import SwiftUI
import AppKit

struct CreateEditor: View {
    enum Kind: String, CaseIterable, Identifiable {
        case clone = "Локальная ВМ", oci = "OCI-образ", ipsw = "macOS IPSW"
        var id: Self { self }
    }
    @ObservedObject var monitor: Monitor
    @Environment(\.dismiss) private var dismiss
    @State private var kind: Kind = .clone
    @State private var name = ""
    @State private var source = ""
    @State private var ipsw = "latest"
    @State private var disk = 100
    @State private var profile = LaunchProfile()
    @State private var validation: String?
    @State private var completed = false

    private var busy: Bool { monitor.maintenance != nil || monitor.listError != nil || !monitor.pending.isEmpty }
    private var validName: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.text("Добавить виртуальную машину")).font(.title2.bold())
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                SettingsRow(L10n.text("Тип источника")) {
                    Picker(L10n.text("Источник"), selection: $kind) {
                        ForEach(Kind.allCases) { Text(L10n.text($0.rawValue)).tag($0) }
                    }.labelsHidden().frame(width: 300, alignment: .leading)
                }
                SettingsRow(L10n.text("Имя новой ВМ")) {
                    TextField(L10n.text("Например, macos-test"), text: $name)
                        .textFieldStyle(.roundedBorder).frame(width: 300)
                }
                SettingsRow(L10n.text("Источник образа")) {
                    switch kind {
                    case .clone:
                        Picker(L10n.text("Остановленная ВМ"), selection: $source) {
                            Text(L10n.text("Выберите ВМ")).tag("")
                            ForEach(monitor.machines.filter { !$0.running && $0.state.lowercased() == "stopped" }) {
                                Text($0.name).tag($0.name)
                            }
                        }.labelsHidden().frame(width: 300, alignment: .leading)
                    case .oci:
                        TextField(L10n.text("ghcr.io/организация/образ:тег"), text: $source)
                            .textFieldStyle(.roundedBorder).frame(width: 300)
                    case .ipsw:
                        HStack(spacing: 8) {
                            Text(ipsw == "latest" ? L10n.text("Последняя macOS") : URL(fileURLWithPath: ipsw).lastPathComponent)
                                .lineLimit(1).truncationMode(.middle).frame(width: 180, alignment: .leading)
                            Button(L10n.text("Файл IPSW…")) { chooseIPSW() }
                            Button(L10n.text("Последняя")) { ipsw = "latest" }
                        }
                    }
                }
                SettingsRow(L10n.text("Диск (ГБ)")) {
                    HStack(spacing: 4) {
                        TextField(L10n.text("Диск"), value: $disk, format: .number)
                            .textFieldStyle(.roundedBorder).frame(width: 85)
                        Stepper("", onIncrement: { if disk < 4000 { disk = min(4000, disk + 10) } },
                                    onDecrement: { if disk > 50 { disk = max(50, disk - 10) } })
                            .labelsHidden()
                    }.disabled(kind != .ipsw)
                }
            }.disabled(busy || completed)
            Text(kind == .oci ? L10n.text("Загрузка образа может потребовать значительного места.") :
                 kind == .clone ? L10n.text("Клонировать можно только остановленную ВМ.") :
                 L10n.text("Выберите локальный IPSW или последнюю поддерживаемую macOS."))
                .font(.caption).foregroundStyle(.secondary)
                .frame(height: 20, alignment: .leading)
            Divider()
            NetworkProfileEditor(network: $profile.network, language: monitor.language, enabled: !busy && !completed)
            FolderSharesEditor(folders: $profile.folders, language: monitor.language, enabled: !busy && !completed, listHeight: 94)
            Text(L10n.text("Папки сохраняются в профиле после создания. Новая ВМ не запускается автоматически."))
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                if let progress = monitor.maintenance {
                    ProgressView().controlSize(.small)
                    Text(progress).font(.caption)
                } else if let message = validation ?? monitor.maintenanceResult {
                    Text(message).font(.caption).lineLimit(2).help(message)
                }
                Spacer()
                Button(completed ? L10n.text("Готово") : L10n.text("Закрыть")) { dismiss() }
                    .disabled(monitor.maintenance != nil)
                if !completed {
                    Button(L10n.text("Создать ВМ")) { submit() }.buttonStyle(.borderedProminent)
                        .disabled(busy || !validName || (kind != .ipsw && source.isEmpty))
                }
            }.frame(height: 34)
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: kind) { _, _ in source = "" }
    }

    private func chooseIPSW() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url, url.pathExtension.lowercased() == "ipsw" else { return }
        ipsw = url.path
    }

    private func submit() {
        let target = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let image = source.trimmingCharacters(in: .whitespacesAndNewlines)
        let mode = kind, restore = ipsw, size = disk, requestedProfile = profile
        // Validate shares before spending time creating/downloading a VM.
        do { _ = try requestedProfile.arguments(name: target, graphics: false) }
        catch { validation = error.localizedDescription; return }
        validation = nil
        monitor.manage(L10n.format("Создание %@", target), onSuccess: {
            monitor.saveProfile(requestedProfile, for: target)
            completed = true
        }) {
            if mode == .ipsw { try Tart.create(name: target, ipsw: restore, disk: size) }
            else { try Tart.clone(source: image, name: target, local: mode == .clone) }
        }
    }
}

struct ResourceEditor: View {
    @ObservedObject var monitor: Monitor
    @State private var selected = ""
    @State private var cpu = 4
    @State private var memory = 8192
    @State private var increaseDisk = false
    @State private var disk = 100
    @State private var confirm = false
    @State private var profile = LaunchProfile()
    @State private var message: String?
    @State private var showingStorage = false
    @State private var storageDetails: VMStorage.Details?

    private var machine: VM? { monitor.machines.first { $0.name == selected } }
    private var dirty: Bool { !selected.isEmpty && profile != monitor.profile(for: selected) }
    private var canEditProfile: Bool {
        machine != nil && machine?.state.lowercased() != "suspended" &&
            monitor.maintenance == nil && monitor.listError == nil && monitor.pending[selected] == nil
    }
    private var canEdit: Bool {
        guard let vm = machine else { return false }
        return !vm.running && vm.state.lowercased() == "stopped" && vm.cpu != nil && vm.memory != nil &&
            monitor.maintenance == nil && monitor.listError == nil && monitor.pending.isEmpty
    }

    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.text("Настройки виртуальной машины")).font(.title2.bold())
            SettingsRow(L10n.text("Виртуальная машина")) {
                Picker(L10n.text("Виртуальная машина"), selection: $selected) {
                    Text(L10n.text("Выберите ВМ")).tag("")
                    ForEach(monitor.machines) { Text($0.name).tag($0.name) }
                }.labelsHidden().frame(width: 300, alignment: .leading)
                    .disabled(dirty)
            }
            Text(machine == nil ? L10n.text("Выберите ВМ.") : canEdit ? L10n.text("ВМ остановлена — ресурсы доступны для изменения.") :
                 machine?.running == true ? L10n.text("ВМ работает. Ресурсы доступны для просмотра; папки применятся при следующем старте.") :
                 L10n.text("Для изменения ресурсов полностью остановите ВМ."))
                .font(.caption).foregroundStyle(.secondary)
                .frame(height: 20, alignment: .topLeading)
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("CPU").font(.caption)
                    HStack(spacing: 4) {
                        TextField("CPU", value: $cpu, format: .number)
                            .textFieldStyle(.roundedBorder).frame(width: 60)
                        Stepper("", onIncrement: { if cpu < ProcessInfo.processInfo.processorCount { cpu += 1 } },
                                    onDecrement: { if cpu > 1 { cpu -= 1 } }).labelsHidden()
                    }.disabled(!canEdit)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.text("Память (МиБ)")).font(.caption)
                    HStack(spacing: 4) {
                        TextField("RAM", value: $memory, format: .number)
                            .textFieldStyle(.roundedBorder).frame(width: 95)
                        Stepper("", onIncrement: {
                            let maximum = Int(ProcessInfo.processInfo.physicalMemory / 1048576)
                            if memory < maximum { memory = min(maximum, max(1024, memory) + 512) }
                        }, onDecrement: { if memory > 1024 { memory = max(1024, memory - 512) } }).labelsHidden()
                    }.disabled(!canEdit)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.text("Диск (ГБ)")).font(.caption)
                    HStack(spacing: 4) {
                        TextField(L10n.text("Диск"), value: $disk, format: .number)
                            .textFieldStyle(.roundedBorder).frame(width: 85)
                        Stepper("", onIncrement: { if disk < 4000 { disk = min(4000, disk + 10) } },
                                    onDecrement: {
                            if let old = machine?.disk, disk > old + 1 { disk = max(old + 1, disk - 10) }
                        }).labelsHidden()
                    }.disabled(!canEdit || !increaseDisk || machine?.disk == nil)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.text("Размер диска")).font(.caption)
                    Toggle(L10n.text("Увеличить"), isOn: $increaseDisk)
                        .disabled(!canEdit || machine?.disk == nil)
                }
                Spacer(minLength: 0)
                Button(L10n.text("Применить")) { confirm = true }.buttonStyle(.borderedProminent)
                    .padding(.top, 17).disabled(!canEdit)
            }.frame(height: 52, alignment: .topLeading)
            SettingsRow(L10n.text("Расположение ВМ")) {
                HStack(spacing: 6) {
                    Text(storageDetails?.path.path ?? "—").font(.caption.monospaced()).lineLimit(1)
                        .truncationMode(.middle).textSelection(.enabled)
                        .help(storageDetails?.path.path ?? "")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        if let details = storageDetails {
                            NSWorkspace.shared.activateFileViewerSelecting([details.path])
                        }
                    } label: { Image(systemName: "folder") }
                        .help(L10n.text("Показать в Finder")).disabled(storageDetails == nil)
                    Button(L10n.text("Диски и копии")) { showingStorage = true }
                }
            }
            Divider()
            NetworkProfileEditor(network: $profile.network, language: monitor.language, enabled: canEditProfile)
            SettingsRow(L10n.text("Режим сна ВМ")) {
                Toggle(L10n.text("Разрешить сон (запуск без окна)"), isOn: $profile.suspendable)
                    .toggleStyle(.switch).disabled(!canEditProfile ||
                        (!profile.suspendable && (!profile.folders.isEmpty || profile.network.mode != .nat)))
                    .help(L10n.text("Сон пока доступен только без общих папок и с сетью NAT."))
            }
            FolderSharesEditor(folders: $profile.folders, language: monitor.language, enabled: canEditProfile, listHeight: 94)
            HStack {
                Text(L10n.text("Профиль применяется при следующем запуске.")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(L10n.text("Сбросить")) { loadProfile() }.disabled(!dirty)
                Button(L10n.text("Сохранить профиль")) { saveProfile() }.buttonStyle(.borderedProminent)
                    .disabled(!dirty || !canEditProfile)
            }.frame(height: 30)
            ScrollView {
                Text(message ?? monitor.maintenanceResult ?? "")
                    .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 28)
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: selected) { _, _ in loadResources(); loadProfile() }
        .task(id: selected) { await refreshStorage() }
        .onChange(of: monitor.maintenance) { _, value in if value == nil { loadResources(); Task { await refreshStorage() } } }
        .sheet(isPresented: $showingStorage) {
            VMStorageEditor(monitor: monitor, selectedName: selected)
                .interactiveDismissDisabled(monitor.maintenance != nil)
        }
        .onChange(of: increaseDisk) { _, value in
            if let old = machine?.disk { disk = value ? max(disk, old + 10) : old }
        }
        .task {
            await monitor.refresh()
            if selected.isEmpty { selected = monitor.machines.first?.name ?? "" }
        }
        .confirmationDialog(L10n.text("Применить новые ресурсы ВМ?"), isPresented: $confirm, titleVisibility: .visible) {
            Button(L10n.text("Применить")) { submit() }
            Button(L10n.text("Отмена"), role: .cancel) {}
        } message: { Text(L10n.text("Перед увеличением диска рекомендуется резервная копия. ВМ не запустится автоматически.")) }
    }

    private func refreshStorage() async {
        let name = selected
        storageDetails = nil
        guard !name.isEmpty else { return }
        let details = try? await Tart.blocking { try VMStorage.details(name) }
        guard !Task.isCancelled, selected == name else { return }
        storageDetails = details
    }

    private func loadResources() {
        cpu = machine?.cpu ?? 4
        memory = Int((machine?.memory ?? 8589934592) / 1048576)
        disk = machine?.disk ?? 100
        increaseDisk = false
    }

    private func loadProfile() {
        profile = selected.isEmpty ? LaunchProfile() : monitor.profile(for: selected)
        message = nil
    }

    private func saveProfile() {
        guard canEditProfile else { return }
        do {
            _ = try profile.arguments(name: selected, graphics: false)
            monitor.saveProfile(profile, for: selected)
            message = L10n.text("Профиль сохранён.")
        } catch { message = error.localizedDescription }
    }

    private func submit() {
        let name = selected, cores = cpu, ram = memory, newDisk = increaseDisk ? disk : nil
        monitor.manage(L10n.format("Ресурсы %@", name)) { try Tart.configure(name: name, cpu: cores, memory: ram, disk: newDisk) }
    }
}
