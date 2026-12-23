import SwiftUI

/// These settings are launch parameters, not changes to a running VM's NIC.
struct NetworkProfileEditor: View {
    @Binding var network: NetworkProfile
    let language: AppLanguage
    let enabled: Bool
    @State private var interfaces: [BridgeInterface] = []

    private func text(_ value: String) -> String { L10n.text(value, language: language) }

    var body: some View {
        SettingsRow(text("Сеть")) {
            HStack(spacing: 8) {
                Picker("", selection: Binding(get: { network.mode }, set: { mode in
                    network.mode = mode
                    // Selecting a bridge never implicitly picks a host NIC.
                    network.interfaceID = nil
                    if mode == .bridged { refresh() }
                })) {
                    Text("NAT").tag(NetworkProfile.Mode.nat)
                    Text(text("Мост")).tag(NetworkProfile.Mode.bridged)
                }
                .labelsHidden().frame(width: 114)
                if network.mode == .bridged {
                    Picker("", selection: Binding(get: { network.interfaceID ?? "" }, set: {
                        network.interfaceID = $0.isEmpty ? nil : $0
                    })) {
                        Text(text("Выберите интерфейс")).tag("")
                        if let id = network.interfaceID, !interfaces.contains(where: { $0.id == id }) {
                            Text(id + " — " + text("Недоступен")).tag(id)
                        }
                        ForEach(interfaces) { iface in
                            Text(iface.displayName == iface.id ? iface.id : "\(iface.displayName) (\(iface.id))").tag(iface.id)
                        }
                    }
                    .labelsHidden().frame(width: 190)
                    Button { refresh() } label: { Image(systemName: "arrow.clockwise") }
                        .accessibilityLabel(text("Обновить интерфейсы"))
                        .help(text("Обновить интерфейсы"))
                    Text(text("Проверьте VPN")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .disabled(!enabled)
        }
        .help(text("Настройки применяются при следующем запуске. Мост может открыть ВМ локальной сети и обойти VPN хоста."))
        .onAppear(perform: refresh)
    }

    private func refresh() { interfaces = BridgeInterface.available }
}
