import SwiftUI
import AppKit

/// Reused for existing and newly created machines. New shares are read-only.
struct FolderSharesEditor: View {
    @Binding var folders: [FolderShare]
    var language: AppLanguage = L10n.current
    var enabled = true
    var listHeight: CGFloat = 132

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(L10n.text("Общие папки", language: language)).font(.headline)
                Spacer()
                Button(L10n.text("Добавить папку…", language: language), action: addFolder).disabled(!enabled)
            }
            List {
                ForEach($folders) { $folder in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 12) {
                            TextField(L10n.text("Имя", language: language), text: $folder.name)
                                .textFieldStyle(.roundedBorder).frame(width: 205)
                            Toggle(L10n.text("Только чтение", language: language), isOn: $folder.readOnly)
                                .frame(width: 160, alignment: .leading)
                            Spacer()
                            Button(role: .destructive) {
                                let id = folder.id
                                folders.removeAll { $0.id == id }
                            } label: { Image(systemName: "minus.circle") }
                            .help(L10n.text("Убрать папку из профиля (не удаляет файлы)", language: language))
                        }
                        Text(folder.path).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }.onDelete { folders.remove(atOffsets: $0) }
            }.frame(height: listHeight)
            .disabled(!enabled)
            .overlay {
                if folders.isEmpty {
                    Text(enabled ? L10n.text("Нет общих папок", language: language) : L10n.text("Выберите ВМ", language: language))
                        .foregroundStyle(.secondary).allowsHitTesting(false)
                }
            }
        }
    }

    private func addFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let name = url.lastPathComponent.isEmpty ? "shared" : url.lastPathComponent
        var candidate = name, suffix = 2
        while folders.contains(where: { $0.name == candidate }) {
            candidate = "\(name)-\(suffix)"
            suffix += 1
        }
        folders.append(FolderShare(name: candidate, path: url.path))
    }
}
