import SwiftUI
import AppKit
import ServiceManagement

struct AppSettings: View {
    @ObservedObject var monitor: Monitor
    @State private var status = SMAppService.mainApp.status
    @State private var error: String?

    private var registered: Bool { status == .enabled || status == .requiresApproval }
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "TartReleaseVersion") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }
    private var statusText: String {
        switch status {
        case .enabled: return L10n.text("Включён")
        case .requiresApproval: return L10n.text("Требуется подтверждение в системных настройках")
        case .notRegistered: return L10n.text("Выключен")
        case .notFound: return L10n.text("Служба недоступна")
        @unknown default: return L10n.text("Статус неизвестен")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.text("Общие настройки")).font(.title2.bold())
            Divider()
            SettingsRow(L10n.text("Версия")) { Text("v\(version)").font(.body.monospaced()) }
            SettingsRow(L10n.text("Язык")) {
                Picker(L10n.text("Язык"), selection: Binding(get: { monitor.language }, set: { monitor.setLanguage($0) })) {
                    Text("English").tag(AppLanguage.english)
                    Text("Русский").tag(AppLanguage.russian)
                }.labelsHidden().frame(width: 230, alignment: .leading)
            }
            SettingsRow(L10n.text("Лицензия")) { Text("MIT") }
            SettingsRow(L10n.text("Автозапуск")) {
                Toggle(L10n.text("Запускать Tart Status при входе в macOS"),
                       isOn: Binding(get: { registered }, set: { change($0) }))
                    .toggleStyle(.switch)
            }
            SettingsRow(L10n.text("Состояние")) {
                Text(statusText).foregroundStyle(.secondary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Text(L10n.text("Запускается только менеджер. Виртуальные машины автоматически не запускаются."))
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(L10n.text("Открыть системные настройки объектов входа…")) {
                SMAppService.openSystemSettingsLoginItems()
            }
            ScrollView {
                if let error { Text(error).foregroundStyle(.red).font(.caption).frame(maxWidth: .infinity, alignment: .leading) }
            }.frame(height: 64)
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    private func refresh() { status = SMAppService.mainApp.status }
    private func change(_ enabled: Bool) {
        error = nil
        do {
            if enabled { if !registered { try SMAppService.mainApp.register() } }
            else if registered { try SMAppService.mainApp.unregister() }
        } catch { self.error = error.localizedDescription }
        refresh()
    }
}
