import SwiftUI
import AppKit

@main
struct TartStatus: App {
    @NSApplicationDelegateAdaptor(StatusBarController.self) private var statusBar
    // The status item and the settings window have explicit AppKit lifetimes.
    var body: some Scene {
        Settings { EmptyView() }
    }
}

final class SettingsSelection: ObservableObject {
    @Published var tab = "general"
    @Published var showingCreator = false
}

struct ManagementTabs: View {
    @ObservedObject var monitor: Monitor
    @ObservedObject var selection: SettingsSelection

    var body: some View {
        // Keep editor state when switching toolbar tabs, including unsaved folder edits.
        ZStack {
            AppSettings(monitor: monitor)
                .opacity(selection.tab == "general" ? 1 : 0)
                .disabled(selection.tab != "general")
                .accessibilityHidden(selection.tab != "general")
            ResourceEditor(monitor: monitor)
                .opacity(selection.tab == "resources" ? 1 : 0)
                .disabled(selection.tab != "resources")
                .accessibilityHidden(selection.tab != "resources")
        }
        .frame(width: 720, height: 540, alignment: .topLeading)
        .sheet(isPresented: $selection.showingCreator) {
            CreateEditor(monitor: monitor).frame(width: 700, height: 540)
                .interactiveDismissDisabled(monitor.maintenance != nil)
        }
    }
}


/// Identical form geometry in all tabs. Only the text/data changes.
struct SettingsRow<Content: View>: View {
    let label: String
    let content: Content

    init(_ label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Text(label).frame(width: 174, alignment: .leading)
            content.frame(width: 450, alignment: .leading)
            Spacer(minLength: 0)
        }.frame(height: 32, alignment: .leading)
    }
}
