// Checks the menu, the shortcuts and the hidden icon. Shows no window and never reaches the fans:
// the root helper refuses this test program, which is also what the error check relies on.
import AppKit
import Carbon.HIToolbox

var failures = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", name); if !ok { failures += 1 } }
func spin(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
func key(_ code: Int, _ text: String, _ flags: NSEvent.ModifierFlags) -> NSEvent {
    NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                     characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: UInt16(code))!
}
func press(_ id: UInt32) {
    var event: EventRef?
    CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, 0, &event)
    var hotKey = EventHotKeyID(signature: 0x57494E44, id: id)
    SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                      MemoryLayout<EventHotKeyID>.size, &hotKey)
    SendEventToEventTarget(event, GetApplicationEventTarget())
}

let defaults = UserDefaults.standard
for name in ["hideMenuIcon", "shortcutAuto", "shortcutBlast", "shortcutSilent"] { defaults.removeObject(forKey: name) }
let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.accessory)
delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
spin(0.3)

func item(_ title: String) -> NSMenuItem { delegate.status.menu!.items.first { $0.title == title }! }
func titles() -> [String] { delegate.status.menu!.items.map { $0.isSeparatorItem ? "-" : $0.title } }
check("menu shows the speed", titles()[0].hasPrefix("Fans at "))
check("menu content", Array(titles().dropFirst()) == ["-", "Auto", "Silent", "Blast", "-", "Shortcuts…", "Hide Menu Icon", "-", "Quit AGK Wind"])
check("starts on Auto", item("Auto").state == .on && item("Silent").state == .off && item("Blast").state == .off)
let all: NSEvent.ModifierFlags = [.control, .option, .shift, .command]
let panel = delegate.panel!
_ = panel.window
func record(_ mode: Mode, _ event: NSEvent) -> String {
    panel.record(panel.buttons[mode]!)
    panel.receive(event, for: mode)
    return panel.note.stringValue
}
check("records a shortcut", record(.blast, key(kVK_ANSI_9, "9", all)) == "Saved.")
check("shows it on the button", panel.buttons[.blast]!.title == "⌃⌥⇧⌘9")
check("shows it in the menu", item("Blast").keyEquivalent == "9")
check("refuses the same keys twice", record(.auto, key(kVK_ANSI_9, "9", all)).hasSuffix("is already in use."))
check("refuses a bare letter", record(.auto, key(kVK_ANSI_K, "k", [])).hasPrefix("Use a letter"))
check("Esc cancels", record(.auto, key(kVK_Escape, "\u{1b}", [])) == "Nothing changed.")
check("records the other mode", record(.auto, key(kVK_ANSI_8, "8", all)) == "Saved.")
check("saves both", defaults.data(forKey: "shortcutAuto") != nil && defaults.data(forKey: "shortcutBlast") != nil)

press(2); spin(1.5)
check("the Blast shortcut calls the helper, and a refusal is shown", delegate.problem != nil && titles().contains(delegate.problem!))
check("a failed Blast stays on Auto", delegate.mode == .auto)

let hide = delegate.status.menu!.items.first { $0.title == "Hide Menu Icon" }!
_ = delegate.perform(hide.action); spin(0.2)
check("hides the icon", !delegate.status.isVisible && defaults.bool(forKey: "hideMenuIcon"))
_ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: false); spin(0.2)
check("opening the app again shows it", delegate.status.isVisible && !defaults.bool(forKey: "hideMenuIcon"))

if let folder = ProcessInfo.processInfo.environment["PICTURES"] {
    for (name, look) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
        panel.window.appearance = NSAppearance(named: look)
        let view = panel.window.contentView!.superview!
        view.layoutSubtreeIfNeeded()
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(folder)/panel-\(name).png"))
    }
}
for name in ["hideMenuIcon", "shortcutAuto", "shortcutBlast", "shortcutSilent"] { defaults.removeObject(forKey: name) }
print(failures == 0 ? "ALL GOOD" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
