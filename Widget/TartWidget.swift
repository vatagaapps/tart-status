import AppIntents
import SwiftUI
import WidgetKit

struct MachineOption: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Виртуальная машина"
    static var defaultQuery = MachineQuery()
    let id: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(id)") }
}

struct MachineQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [MachineOption] {
        identifiers.map { MachineOption(id: $0) }
    }
    func suggestedEntities() async throws -> [MachineOption] {
        Snapshot.read()?.machines.map { MachineOption(id: $0.name) } ?? []
    }
}

struct SelectionIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Настройка Tart"
    @Parameter(title: "ВМ для малого виджета или первая в списке")
    var machine: MachineOption?
}

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot?
    let selected: String?
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry {
        let sample = VM(name: "macOS", running: true, state: "running", disk: 100,
                        ip: "192.168.64.5", cpu: 4, memory: 8589934592)
        return Entry(date: .now, snapshot: Snapshot(date: .now, machines: [sample],
                     pending: [:], failed: false), selected: nil)
    }

    func snapshot(for configuration: SelectionIntent, in context: Context) async -> Entry {
        Entry(date: .now, snapshot: Snapshot.read(), selected: configuration.machine?.id)
    }

    func timeline(for configuration: SelectionIntent, in context: Context) async -> Timeline<Entry> {
        let entry = await snapshot(for: configuration, in: context)
        let staleDate = max(entry.date, (entry.snapshot?.date ?? entry.date).addingTimeInterval(3600))
        let stale = Entry(date: staleDate, snapshot: entry.snapshot, selected: entry.selected)
        let entries = staleDate > entry.date ? [entry, stale] : [entry]
        return Timeline(entries: entries, policy: .after(entry.date.addingTimeInterval(900)))
    }
}

struct MachineView: View {
    @Environment(\.widgetFamily) private var family
    let entry: Entry
    private var small: Bool { family == .systemSmall }
    private var large: Bool { family == .systemLarge }
    private var language: AppLanguage { entry.snapshot?.language ?? L10n.current }
    private var stale: Bool {
        guard let snapshot = entry.snapshot else { return false }
        return entry.date.timeIntervalSince(snapshot.date) >= 3600
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Label("Tart", systemImage: "desktopcomputer").font(.headline)
                Spacer()
                if !small, let state = entry.snapshot, !state.failed, !stale {
                    Text("\(state.machines.filter(\.running).count) / \(state.machines.count)")
                        .monospacedDigit().foregroundStyle(.secondary)
                }
                Button(intent: VMCommand(start: false)) {
                    Image(systemName: "arrow.clockwise")
                }.buttonStyle(.plain).accessibilityLabel(L10n.text("Обновить", language: language))
            }
            if let state = entry.snapshot, !state.failed {
                if stale {
                    Text(L10n.text("Статус устарел", language: language)).foregroundStyle(.orange).font(.caption)
                }
                content(state).invalidatableContent()
            } else {
                Text(entry.snapshot == nil ? L10n.text("Откройте Tart Status", language: language) : L10n.text("Tart недоступен", language: language))
            }
            Spacer(minLength: 0)

        }
        .font(.caption)
        .containerBackground(.background, for: .widget)
    }

    @ViewBuilder private func content(_ state: Snapshot) -> some View {
        let selected = state.machines.first { $0.name == entry.selected }
        let machines = (selected.map { [$0] } ?? []) + state.machines.filter { $0.name != entry.selected }
        if small && entry.selected != nil && selected == nil {
            Text(L10n.text("ВМ не найдена. Измените выбор.", language: language))
        } else if machines.isEmpty {
            Text(L10n.text("Нет локальных ВМ", language: language))
        } else {
            ForEach(machines.prefix(small ? 1 : large ? 4 : 2)) { vm in
                Divider()
                if small {
                    details(vm)
                    control(vm, state)
                } else {
                    HStack {
                        details(vm)
                        Spacer(minLength: 4)
                        control(vm, state)
                    }
                }
            }
        }
    }

    private func details(_ vm: VM) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(vm.name).font(.subheadline.bold()).lineLimit(1)
            HStack(spacing: 4) {
                Circle().fill(stale ? Color.orange : vm.running ? Color.green : .gray).frame(width: 7, height: 7)
                Text(stale ? L10n.format("Было: %@", vm.status(in: language), language: language) : vm.status(in: language))
                if !small && vm.running { Text(vm.ip ?? "IP —").foregroundStyle(.secondary) }
            }.lineLimit(1)
            if small && vm.running { Text(vm.ip ?? "IP —").lineLimit(1) }
            if large {
                let cpu = vm.cpu.map { String($0) } ?? "—"
                let ram = vm.memory.map { String(format: "%.1f", Double($0) / 1073741824) } ?? "—"
                let disk = vm.disk.map { String($0) } ?? "—"
                Text(L10n.format("%@ CPU · %@ ГиБ RAM · %@ ГБ диск", cpu, ram, disk, language: language))
                    .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }

    @ViewBuilder private func control(_ vm: VM, _ state: Snapshot) -> some View {
        if stale {
            Text(L10n.text("Обновите", language: language)).foregroundStyle(.secondary)
        } else if let start = state.pending[vm.name] {
            Text(start ? L10n.text("Запуск…", language: language) : L10n.text("Остановка…", language: language))
        } else {
            HStack(spacing: 4) {
                Button(intent: VMCommand(name: vm.name, start: !vm.running)) {
                    Image(systemName: vm.running ? "stop.fill" : "play.fill")
                }.accessibilityLabel(vm.running ? L10n.text("Стоп", language: language) :
                    L10n.text(vm.state.lowercased() == "suspended" ? "Возобновить" : "Старт", language: language))
                if !vm.running && vm.state.lowercased() != "suspended" {
                    Button(intent: VMCommand(name: vm.name, start: true, graphics: true)) {
                        Image(systemName: "macwindow")
                    }.accessibilityLabel(L10n.text("Запустить с GUI", language: language))
                }
            }.controlSize(.small).buttonStyle(.bordered)
        }
    }
}

@main
struct TartWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Snapshot.kind, intent: SelectionIntent.self, provider: Provider()) {
            MachineView(entry: $0)
        }
        .configurationDisplayName("Tart Status")
        .description(L10n.text("Статус и управление локальными ВМ"))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
