import AppIntents
import Foundation
import WidgetKit

struct VMCommand: AppIntent {
    static var title: LocalizedStringResource = "Управление Tart"
    // The extension performs the intent directly. The running menu app remains
    // the only process allowed to execute Tart commands.
    static var openAppWhenRun: Bool { false }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Имя") var name: String
    @Parameter(title: "Запустить") var start: Bool
    @Parameter(title: "С графическим окном", default: false) var graphics: Bool

    init() {}
    init(name: String = "", start: Bool, graphics: Bool = false) {
        self.name = name; self.start = start; self.graphics = graphics
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let request = WidgetRequest(name: name, action: name.isEmpty ? .refresh : start ? (graphics ? .gui : .start) : .stop)
        guard let directory = WidgetMailbox.directory else {
            return .result(dialog: "\(L10n.text("Откройте Tart Status на Mac."))")
        }
        do {
            try WidgetMailbox.submit(request, at: directory)
            // Give the menu app time to acknowledge and persist its latest state.
            for _ in 0..<30 {
                if let ack = WidgetMailbox.acknowledgement(request, at: directory) {
                    WidgetCenter.shared.reloadTimelines(ofKind: Snapshot.kind)
                    return .result(dialog: "\(ack.message)")
                }
                try? await Task.sleep(for: .milliseconds(200))
            }
            WidgetCenter.shared.reloadTimelines(ofKind: Snapshot.kind)
            return .result(dialog: "\(L10n.text("Нет подтверждения. Проверьте, что Tart Status открыт."))")
        } catch {
            return .result(dialog: "\(L10n.text("Не удалось передать команду Tart Status."))")
        }
    }
}
