import Foundation
@main struct WidgetMailboxTests {
    static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let request = WidgetRequest(name: "", action: .refresh)
        try WidgetMailbox.submit(request, at: directory)
        let received = WidgetMailbox.take(at: directory)
        precondition(received.count == 1 && received[0].id == request.id)
        precondition(WidgetMailbox.take(at: directory).isEmpty)
        try WidgetMailbox.acknowledge(request, message: "OK", at: directory)
        precondition(WidgetMailbox.acknowledgement(request, at: directory)?.message == "OK")
        let stale = WidgetRequest(name: "example-vm", action: .start, date: Date().addingTimeInterval(-60))
        let bad = WidgetRequest(name: "../example-vm", action: .stop)
        precondition(!stale.valid() && !bad.valid())
        let staleFile = directory.appendingPathComponent(stale.id.uuidString + ".request")
        try JSONEncoder().encode(stale).write(to: staleFile)
        precondition(WidgetMailbox.take(at: directory).isEmpty)
        print("PASS: queue round trip, acknowledgement, single consumption, expiry and invalid names")
    }
}
