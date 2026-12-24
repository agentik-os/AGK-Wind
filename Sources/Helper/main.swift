// Root helper of AGK Wind. Auto: macOS decides. Silent: every fan at its own minimum. Blast: every fan at its own maximum.
// Silent and Blast live as long as the app that asked for them: if the app quits or crashes, the fans return to Auto.
import Foundation

final class FanControl {
    private let smc: SMC
    private let fans: [Int]
    private let modeKey: (Int) -> String

    init() throws {
        let smc = try SMC()
        self.smc = smc
        fans = Array(0..<Int(try smc.read("FNum").first ?? 0))
        guard !fans.isEmpty else { throw SMC.Failure(description: "This Mac has no fan") }
        // M5 names the mode key F0md, earlier chips F0Md.
        let lower = (try? smc.read("F0md")) != nil
        modeKey = { "F\($0)\(lower ? "md" : "Md")" }
    }

    func auto() throws {
        // Try every fan before reporting a failure.
        var failure: Error?
        for fan in fans {
            do { try smc.write(modeKey(fan), [0]) } catch { failure = error }
        }
        if let failure { throw failure }
    }

    /// Holds every fan at its own limit: "Mx" for the maximum, "Mn" for the minimum.
    func hold(_ limit: String) throws {
        // The SMC takes about 0.1 s to show a new target, so ask, then check for up to 2 s.
        var waiting = fans
        for _ in 0..<40 {
            waiting = try waiting.filter { try !isHeld(fan: $0, at: limit) }
            if waiting.isEmpty { return }
            usleep(50_000)
        }
        throw SMC.Failure(description: "Fan \(waiting[0]) did not obey")
    }

    /// True when the fan is already held; otherwise asks for it.
    private func isHeld(fan: Int, at limit: String) throws -> Bool {
        let speed = try smc.float("F\(fan)\(limit)")
        guard speed > 0 else { throw SMC.Failure(description: "Fan \(fan) reports no limit") }
        let manual = try smc.read(modeKey(fan)) == [1]
        let onTarget = try smc.float("F\(fan)Tg") == speed
        if !manual { try smc.write(modeKey(fan), [1]) }
        if !onTarget { try smc.write("F\(fan)Tg", float: speed) }
        return manual && onTarget
    }

    /// Hottest part of the processor in °C, or nil when it cannot be read.
    func heat() -> Float? {
        guard let value = try? smc.float("TCMb"), value > 0, value < 150 else { return nil }
        return value
    }
}

/// All state is touched on `queue` only.
final class Service: NSObject, NSXPCListenerDelegate {
    // Silent gives the fans back to macOS at `hot` and takes them again at `cool`.
    static let hot: Float = 95, cool: Float = 80

    let queue = DispatchQueue(label: "com.agentik.wind.fans")
    let fans: FanControl
    private var mode = Mode.auto
    private var owner: ObjectIdentifier?
    private var tooHot = false
    private var timer: DispatchSourceTimer?

    init(fans: FanControl) {
        self.fans = fans
        super.init()
        // macOS takes the fans back after sleep, and Silent has to watch the heat.
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 2, repeating: 2)
        timer.setEventHandler { [weak self] in
            guard let self, self.mode != .auto else { return }
            do { try self.apply() } catch { try? self.fans.auto() }
        }
        timer.resume()
        self.timer = timer
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        let client = ObjectIdentifier(connection)
        connection.exportedInterface = NSXPCInterface(with: WindHelper.self)
        connection.exportedObject = Client(id: client, service: self)
        connection.invalidationHandler = { [weak self] in
            self?.queue.async { if self?.owner == client { self?.release() } }
        }
        connection.resume()
        return true
    }

    func set(_ name: String, for client: ObjectIdentifier) -> String? {
        guard let wanted = Mode(rawValue: name) else { return "Unknown mode" }
        do {
            mode = wanted
            owner = wanted == .auto ? nil : client
            tooHot = false
            try apply()
            return nil
        } catch {
            release()
            return "\(error)"
        }
    }

    private func apply() throws {
        switch mode {
        case .auto: try fans.auto()
        case .blast: try fans.hold("Mx")
        case .silent:
            guard let heat = fans.heat() else { throw SMC.Failure(description: "Silent needs a heat sensor") }
            let serious = ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
            if heat >= Self.hot || serious { tooHot = true } else if heat <= Self.cool { tooHot = false }
            if tooHot { try fans.auto() } else { try fans.hold("Mn") }
        }
    }

    func release() {
        mode = .auto
        owner = nil
        try? fans.auto()
    }
}

final class Client: NSObject, WindHelper {
    let id: ObjectIdentifier
    weak var service: Service?
    init(id: ObjectIdentifier, service: Service) { self.id = id; self.service = service }

    func setMode(_ name: String, reply: @escaping (String?) -> Void) {
        guard let service else { return reply("Helper is stopping") }
        service.queue.async { reply(service.set(name, for: self.id)) }
    }
}

do {
    // install.sh writes here the signature of the one app this helper obeys, in a file only root can change.
    guard CommandLine.arguments.count == 2, !CommandLine.arguments[1].isEmpty else {
        throw SMC.Failure(description: "No app signature given")
    }
    let service = Service(fans: try FanControl())
    // A helper that starts has no client yet, so nothing may still hold the fans (for example after a crash).
    service.queue.sync { service.release() }

    signal(SIGTERM, SIG_IGN)
    let stop = DispatchSource.makeSignalSource(signal: SIGTERM, queue: service.queue)
    stop.setEventHandler { service.release(); exit(0) }
    stop.resume()

    let listener = NSXPCListener(machServiceName: helperName)
    listener.setConnectionCodeSigningRequirement(CommandLine.arguments[1])
    listener.delegate = service
    listener.resume()
    withExtendedLifetime((service, stop, listener)) { dispatchMain() }
} catch {
    FileHandle.standardError.write(Data("AGK Wind helper: \(error)\n".utf8))
    exit(1)
}
