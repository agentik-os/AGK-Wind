// AGK Wind: a menu bar switch for the fans. Silent, Auto or Blast.
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private(set) var shortcuts: Shortcuts!
    private(set) var panel: ShortcutPanel!
    private(set) var mode = Mode.auto
    private(set) var problem: String?
    private var connection: NSXPCConnection?
    private let smc = try? SMC()
    private let speed = NSMenuItem()
    private var ticker: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        shortcuts = Shortcuts { [weak self] in self?.select($0) }
        panel = ShortcutPanel(shortcuts: shortcuts) { [weak self] in self?.refresh() }
        status.isVisible = !UserDefaults.standard.bool(forKey: "hideMenuIcon")
        refresh()
    }

    /// Opening the app again brings a hidden icon back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        setHidden(false)
        return false
    }

    // MARK: Fans

    private func select(_ wanted: Mode) {
        let connection = self.connection ?? connect()
        let finish = { [weak self] (problem: String?) in
            DispatchQueue.main.async {
                guard let self else { return }
                self.problem = problem
                // After a failure the helper has already returned the fans to Auto.
                if problem == nil { self.mode = wanted } else { self.mode = .auto; NSSound.beep() }
                self.refresh()
            }
        }
        let helper = connection.remoteObjectProxyWithErrorHandler { _ in finish("Fan helper is not available") }
        (helper as? WindHelper)?.setMode(wanted.rawValue, reply: finish)
    }

    private func connect() -> NSXPCConnection {
        // .privileged: only a service installed by root can answer under this name.
        let new = NSXPCConnection(machServiceName: helperName, options: .privileged)
        new.remoteObjectInterface = NSXPCInterface(with: WindHelper.self)
        // The helper stopped: its fans are on Auto again, so say so.
        let lost = { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.connection === new else { return }
                self.connection = nil
                self.mode = .auto
                self.refresh()
            }
        }
        new.interruptionHandler = { lost(); new.invalidate() }
        new.invalidationHandler = lost
        new.resume()
        connection = new
        return new
    }

    // MARK: Menu

    private func refresh() {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        speed.menu?.removeItem(speed)
        speed.isEnabled = false
        speed.title = speedText()
        menu.addItem(speed)
        menu.addItem(.separator())
        if let problem {
            menu.addItem(withTitle: problem, action: nil, keyEquivalent: "").isEnabled = false
            menu.addItem(.separator())
        }
        for (index, choice) in Mode.allCases.enumerated() {
            let item = menu.addItem(withTitle: choice.rawValue, action: #selector(choose(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.state = choice == mode ? .on : .off
            if let shortcut = shortcuts.current[choice] {
                item.keyEquivalent = shortcut.key
                item.keyEquivalentModifierMask = shortcut.flags
            }
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Shortcuts…", action: #selector(showShortcuts), keyEquivalent: "").target = self
        let hide = menu.addItem(withTitle: "Hide Menu Icon", action: #selector(hideIcon), keyEquivalent: "")
        hide.target = self
        hide.toolTip = "Shortcuts keep working. Open AGK Wind again to show the icon."
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit AGK Wind", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")

        status.menu = menu
        status.button?.image = Glyph.menuBar(mode)
        status.button?.setAccessibilityLabel("AGK Wind, \(mode.rawValue)")
        status.button?.toolTip = "AGK Wind: \(mode.rawValue)"
    }

    /// The real speed, read from the fans themselves, so anyone can see what a mode does.
    private func speedText() -> String {
        guard let smc, let count = try? smc.read("FNum").first else { return "Fan speed unknown" }
        let fans = (0..<Int(count)).compactMap { fan -> (Float, Float)? in
            guard let now = try? smc.float("F\(fan)Ac"), let top = try? smc.float("F\(fan)Mx"), top > 0 else { return nil }
            return (now, top)
        }
        guard !fans.isEmpty else { return "Fan speed unknown" }
        let share = fans.map { $0.0 / $0.1 }.reduce(0, +) / Float(fans.count)
        let text = "Fans at \(Int((share * 100).rounded())) %  (" + fans.map { "\(Int($0.0))" }.joined(separator: " and ") + " rpm)"
        let given = (try? smc.read("F0md")) ?? (try? smc.read("F0Md"))
        return mode == .silent && given == [0] ? text + ", too hot for Silent" : text
    }

    func menuWillOpen(_ menu: NSMenu) {
        speed.title = speedText()
        let ticker = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.speed.title = self.speedText()
        }
        RunLoop.main.add(ticker, forMode: .common)
        self.ticker = ticker
    }

    func menuDidClose(_ menu: NSMenu) { ticker?.invalidate(); ticker = nil }

    @objc private func choose(_ sender: NSMenuItem) { select(Mode.allCases[sender.tag]) }
    @objc private func showShortcuts() { panel.show() }
    @objc private func hideIcon() { setHidden(true) }

    private func setHidden(_ hidden: Bool) {
        UserDefaults.standard.set(hidden, forKey: "hideMenuIcon")
        status.isVisible = !hidden
    }
}
