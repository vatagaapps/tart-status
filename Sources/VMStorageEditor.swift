import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct VMStorageEditor: View {
    @ObservedObject var monitor: Monitor
    let selectedName: String
    @Environment(\.dismiss) private var dismiss
    @State private var details: VMStorage.Details?
    @State private var readError: String?
    @State private var archive: URL?
    @State private var importedName = ""
    @State private var importPrompt = false

    private var machine: VM? { monitor.machines.first { $0.name == selectedName } }
    private var busy: Bool { monitor.maintenance != nil || monitor.listError != nil || !monitor.pending.isEmpty }
    private var canBackup: Bool { machine.map(VMStorage.isStopped) == true && !busy }

    private func byteSize(_ bytes: Int64?) -> String {
        guard let bytes else { return "—" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.text("Хранилище и резервные копии")).font(.title2.bold())
            Divider()
            if let details {
                Text(selectedName).font(.headline)
                Text(details.path.path).font(.caption.monospaced()).textSelection(.enabled).lineLimit(3)
                HStack { Text(L10n.text("На диске (локальный файл ВМ)")); Spacer(); Text(byteSize(details.allocated)).monospacedDigit() }
                HStack {
                    Text(L10n.text("Свободно на томе"))
                    if let volume = details.volumeName { Text(volume).foregroundStyle(.secondary).lineLimit(1) }
                    Spacer()
                    Text(byteSize(details.volumeFree)).monospacedDigit()
                }
                Text(L10n.text("Размер учитывает разрежённые файлы, но не исключает общие блоки APFS.")).font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button(L10n.text("Показать в Finder")) { NSWorkspace.shared.activateFileViewerSelecting([details.path]) }
                    Button(L10n.text("Обновить")) { Task { await refresh() } }
                }
            } else if let readError {
                Text(readError).font(.caption).foregroundStyle(.secondary)
            } else if selectedName.isEmpty {
                Text(L10n.text("Выберите ВМ.")).foregroundStyle(.secondary)
            } else {
                ProgressView().controlSize(.small)
            }
            Divider()
            Text(L10n.text("Резервные копии .tvm")).font(.headline)
            Text(L10n.text("Экспорт доступен только для остановленной ВМ. Архив содержит данные ВМ; общие папки и профили запуска Tart Status не копируются."))
                .font(.caption).fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
            HStack {
                Button(L10n.text("Экспорт…")) { chooseExport() }.disabled(!canBackup)
                Button(L10n.text("Импорт…")) { chooseImport() }.disabled(busy)
            }
            if let progress = monitor.maintenance { ProgressView(); Text(progress).font(.caption) }
            if let result = monitor.maintenanceResult, monitor.maintenance == nil {
                Text(result).font(.caption).textSelection(.enabled).lineLimit(4)
            }
            Spacer()
            HStack { Spacer(); Button(L10n.text("Закрыть")) { dismiss() }.disabled(monitor.maintenance != nil) }
        }
        .padding(22)
        .frame(width: 580, height: 430)
        .interactiveDismissDisabled(monitor.maintenance != nil)
        .task(id: selectedName) { await refresh() }
        .onChange(of: monitor.maintenance) { _, value in if value == nil { Task { await refresh() } } }
        .alert(L10n.text("Импорт новой ВМ"), isPresented: $importPrompt) {
            TextField(L10n.text("Имя новой ВМ"), text: $importedName)
            Button(L10n.text("Отмена"), role: .cancel) { archive = nil }
            Button(L10n.text("Импортировать")) { submitImport() }
        } message: {
            Text(L10n.text("Будет создана новая ВМ. Архив и существующие ВМ не изменяются."))
        }
    }

    private func refresh() async {
        guard !selectedName.isEmpty else { return }
        let name = selectedName
        do { details = try await Tart.blocking { try VMStorage.details(name) }; readError = nil }
        catch { details = nil; readError = error.localizedDescription }
    }

    private func chooseExport() {
        guard canBackup else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = selectedName + ".tvm"
        if let type = UTType(filenameExtension: "tvm") { panel.allowedContentTypes = [type] }
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        let name = selectedName
        monitor.manage(L10n.format("Экспорт %@", name)) { try VMStorage.backup(name: name, destination: destination) }
    }

    private func chooseImport() {
        guard !busy else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if let type = UTType(filenameExtension: "tvm") { panel.allowedContentTypes = [type] }
        guard panel.runModal() == .OK, let source = panel.url else { return }
        archive = source
        importedName = source.deletingPathExtension().lastPathComponent + "-restored"
        importPrompt = true
    }

    private func submitImport() {
        guard let source = archive, !busy else { return }
        archive = nil
        let name = importedName.trimmingCharacters(in: .whitespacesAndNewlines)
        monitor.manage(L10n.format("Импорт %@", name)) { try VMStorage.restore(name: name, archive: source) }
    }
}
