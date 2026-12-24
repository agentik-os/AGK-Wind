import AppKit
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt
    var key: String

    static let defaults: [Mode: Shortcut] = {
        let flags = NSEvent.ModifierFlags([.control, .option, .command]).rawValue
        return [.auto: Shortcut(keyCode: UInt32(kVK_ANSI_A), modifiers: flags, key: "a"),
                .silent: Shortcut(keyCode: UInt32(kVK_ANSI_S), modifiers: flags, key: "s"),
                .blast: Shortcut(keyCode: UInt32(kVK_ANSI_B), modifiers: flags, key: "b")]
    }()

    var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    /// nil unless the event is a letter, digit or sign with Command, Control or Option.
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard !flags.isDisjoint(with: [.command, .control, .option]),
              let key = event.characters(byApplyingModifiers: [])?.lowercased(),
              let scalar = key.unicodeScalars.first, scalar.value > 32, scalar.value != 127,
              !(0xF700...0xF8FF).contains(scalar.value) else { return nil }
        self.init(keyCode: UInt32(event.keyCode), modifiers: flags.rawValue, key: key)
    }

    init(keyCode: UInt32, modifiers: UInt, key: String) {
        self.keyCode = keyCode; self.modifiers = modifiers; self.key = key
    }

    var label: String {
        [(NSEvent.ModifierFlags.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
            .filter { flags.contains($0.0) }.map(\.1).joined() + key.uppercased()
    }

    var carbonFlags: UInt32 {
        [(NSEvent.ModifierFlags.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey)]
            .filter { flags.contains($0.0) }.reduce(0) { $0 | UInt32($1.1) }
    }
}

/// System-wide shortcuts. Needs no Accessibility permission.
final class Shortcuts {
    private(set) var current: [Mode: Shortcut] = [:]
    private var registered: [Mode: EventHotKeyRef] = [:]
    private let action: (Mode) -> Void

    init(action: @escaping (Mode) -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let shortcuts = Unmanaged<Shortcuts>.fromOpaque(context!).takeUnretainedValue()
            if Int(id.id) < Mode.allCases.count { shortcuts.action(Mode.allCases[Int(id.id)]) }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)

        for mode in Mode.allCases {
            let saved = UserDefaults.standard.data(forKey: "shortcut" + mode.rawValue)
            let shortcut = saved.flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? Shortcut.defaults[mode]!
            if register(shortcut, for: mode) { current[mode] = shortcut }
        }
    }

    /// Returns false, and keeps the old shortcut, when the new one is already taken.
    func set(_ shortcut: Shortcut, for mode: Mode) -> Bool {
        if current[mode] == shortcut { return true }
        guard !current.contains(where: { $0.key != mode && $0.value.keyCode == shortcut.keyCode
                                         && $0.value.modifiers == shortcut.modifiers }) else { return false }
        let old = registered[mode]
        guard register(shortcut, for: mode) else { return false }
        if let old { UnregisterEventHotKey(old) }
        current[mode] = shortcut
        UserDefaults.standard.set(try? JSONEncoder().encode(shortcut), forKey: "shortcut" + mode.rawValue)
        return true
    }

    private func register(_ shortcut: Shortcut, for mode: Mode) -> Bool {
        var reference: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x57494E44), id: UInt32(Mode.allCases.firstIndex(of: mode)!))
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.carbonFlags, id, GetApplicationEventTarget(),
                                         OptionBits(kEventHotKeyExclusive), &reference)
        guard status == noErr, let reference else { return false }
        registered[mode] = reference
        return true
    }
}

/// A small window with one shortcut button for each mode.
final class ShortcutPanel: NSObject, NSWindowDelegate {
    private let shortcuts: Shortcuts
    private let changed: () -> Void
    private(set) var buttons: [Mode: NSButton] = [:]
    let note = NSTextField(labelWithString: "")
    private var recording: Mode?
    private var monitor: Any?
    private(set) lazy var window = makeWindow()

    init(shortcuts: Shortcuts, changed: @escaping () -> Void) {
        self.shortcuts = shortcuts
        self.changed = changed
    }

    func show() {
        stop("Click a shortcut, then press the new keys.")
        if !window.isVisible { window.center() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let rows = Mode.allCases.enumerated().map { index, mode -> [NSView] in
            let button = NSButton(title: "", target: self, action: #selector(record(_:)))
            button.bezelStyle = .rounded
            button.tag = index
            button.setAccessibilityLabel("\(mode.rawValue) shortcut")
            button.widthAnchor.constraint(equalToConstant: 212).isActive = true
            buttons[mode] = button
            return [NSTextField(labelWithString: mode.rawValue), button]
        }
        let grid = NSGridView(views: rows)
        grid.rowSpacing = 12
        grid.columnSpacing = 24
        grid.rowAlignment = .firstBaseline
        grid.setContentHuggingPriority(.required, for: .vertical)
        note.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        note.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [grid, note])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 20, right: 24)
        stack.widthAnchor.constraint(equalToConstant: 320).isActive = true

        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "AGK Wind Shortcuts"
        window.isReleasedWhenClosed = false
        window.contentView = stack
        window.setContentSize(stack.fittingSize)
        window.delegate = self
        return window
    }

    @objc func record(_ sender: NSButton) {
        stop("Esc cancels.")
        let mode = Mode.allCases[sender.tag]
        recording = mode
        sender.title = "Press keys…"
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.receive(event, for: mode)
            return nil
        }
    }

    func receive(_ event: NSEvent, for mode: Mode) {
        if event.keyCode == UInt16(kVK_Escape) { return stop("Nothing changed.") }
        guard let shortcut = Shortcut(event: event) else {
            note.stringValue = "Use a letter or digit with ⌘, ⌃ or ⌥."
            return
        }
        let accepted = shortcuts.set(shortcut, for: mode)
        stop(accepted ? "Saved." : "\(shortcut.label) is already in use.")
        changed()
    }

    private func stop(_ message: String) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = nil
        _ = window
        for mode in Mode.allCases { buttons[mode]?.title = shortcuts.current[mode]?.label ?? "Not set" }
        note.stringValue = message
    }

    func windowDidResignKey(_ notification: Notification) { if recording != nil { stop("Nothing changed.") } }
    func windowWillClose(_ notification: Notification) { stop("") }
}
