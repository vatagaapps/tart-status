import AppKit

@main
struct ShortcutTests {
    static func main() {
        precondition(TartShortcut.match(characters: ",", modifiers: [.command]) == .settings)
        precondition(TartShortcut.match(characters: "n", modifiers: [.command]) == .create)
        precondition(TartShortcut.match(characters: "R", modifiers: [.command, .capsLock]) == .refresh)
        for key in [",", "n", "r"] {
            for modifiers: NSEvent.ModifierFlags in [[], [.shift], [.control], [.option], [.command, .shift], [.command, .option], [.command, .control], [.command, .function]] {
                precondition(TartShortcut.match(characters: key, modifiers: modifiers) == nil)
            }
        }
        for key in ["\u{1b}", "s", "q", "w", "x", ""] {
            precondition(TartShortcut.match(characters: key, modifiers: [.command]) == nil)
        }
        precondition(TartShortcut.match(characters: nil, modifiers: [.command]) == nil)
        print("PASS: only exact Command+comma/N/R are recognized; repeats handled by the local monitor, Escape and unsafe actions pass through.")
    }
}
