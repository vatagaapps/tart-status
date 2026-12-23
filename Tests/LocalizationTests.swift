import Foundation
@main struct LocalizationTests {
    static func main() throws {
        precondition(L10n.defaultLanguage == .english)
        precondition(AppLanguage.allCases == [.english, .russian])
        precondition(L10n.text("Настройки ВМ", language: .russian) == "Настройки ВМ")
        precondition(L10n.text("Настройки ВМ", language: .english) == "VM Settings")
        precondition(L10n.format("Остановить «%@»?", "example-vm", language: .english) == "Stop “example-vm”?")
        let vm = VM(name:"example-vm",running:true,state:"running",disk:140,ip:nil,cpu:6,memory:10737418240)
        precondition(vm.status(in: .english) == "Running")
        precondition(vm.status(in: .russian) == "Работает")
        let snapshot = Snapshot(date:.now,machines:[vm],pending:[:],failed:false,language:.english)
        let data = try JSONEncoder().encode(snapshot)
        let state = try JSONDecoder().decode(Snapshot.self,from:data)
        precondition(state.language == .english)
        var old = try JSONSerialization.jsonObject(with:data) as! [String:Any]
        old.removeValue(forKey:"language")
        let oldData = try JSONSerialization.data(withJSONObject:old)
        let oldState = try JSONDecoder().decode(Snapshot.self,from:oldData)
        precondition(oldState.language == nil)
        print("PASS: bilingual interface, interpolated VM name and backwards-compatible widget snapshot")
    }
}
