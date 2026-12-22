import AppKit
import ServiceManagement
import SwiftUI

struct Group: Identifiable {
    let id: pid_t, name: String, pids: [pid_t], cpu: Double, mem: UInt64, app: NSRunningApplication?, protected: Bool
}

@MainActor final class Model: ObservableObject {
    static let shared = Model()
    private let d = UserDefaults.standard

    @Published var temp: Double?
    @Published var swap = 0.0
    @Published var pressure: Int32 = 1
    @Published var groups: [Group] = []
    @Published var chilled: Set<pid_t> = []      // group root pids
    @Published var logins: [LoginItem] = []
    @Published var boosting = false
    @Published var gaming = false
    @Published var flight = Flight()
    @Published var poke = -100.0
    @Published var report: (apps: Int, before: Double, after: Double?)?
    @Published var restarting: Set<pid_t> = []
    @Published var dismissed: Set<pid_t> = []
    @Published var visible = true
    @Published var holdOrder = false              // the list stays still while the pointer is on it
    @Published var note = ""

    @Published var autoBoost: Bool { didSet { d.set(autoBoost, forKey: "autoBoost") } }
    @Published var lowRes: Bool { didSet { d.set(lowRes, forKey: "lowRes") } }
    @Published var autoChill: Bool { didSet { d.set(autoChill, forKey: "autoChill"); if !autoChill && !boosting { warmAll() } } }
    @Published var fps: Int { didSet { d.set(fps, forKey: "fps"); applyRoblox() } }
    @Published var quality: Int { didSet { d.set(quality, forKey: "quality"); applyRoblox() } }
    @Published var atLogin: Bool = SMAppService.mainApp.status == .enabled {
        didSet {
            guard atLogin != (SMAppService.mainApp.status == .enabled) else { return }
            do { try atLogin ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
            catch { note = error.localizedDescription }
        }
    }

    private var last: [pid_t: Double] = [:], lastTime = 0.0
    private var busy: [pid_t: Int] = [:]
    private var manual: Set<pid_t> = []
    private var timer: Timer?
    private var watch: NSKeyValueObservation?
    private var robloxOn = false

    // Audio, calls and remote control would stutter on background policy.
    private let keep: Set<String> = ["spotify", "music", "zoom", "zoom.us", "discord", "facetime", "teams", "obs", "rustdesk", "roblox", "robloxstudio", "sentfinder", "9remote"]
    private let browsers: Set<String> = ["zen", "firefox", "safari", "chrome", "arc", "brave", "edge", "dia"]
    private var reportIn = 0

    init() {
        d.register(defaults: ["autoBoost": true, "lowRes": false, "autoChill": true, "fps": 144, "quality": 5])
        autoBoost = d.bool(forKey: "autoBoost"); lowRes = d.bool(forKey: "lowRes"); autoChill = d.bool(forKey: "autoChill")
        fps = d.integer(forKey: "fps"); quality = d.integer(forKey: "quality")
    }

    func start() {
        // Undo anything a crashed run left behind.
        if d.bool(forKey: "dirty") { scan(); for g in groups { for p in g.pids { Sys.setBackground(p, false) } }; d.set(false, forKey: "dirty") }
        if d.bool(forKey: "forcedGameMode") { setGameMode(false) }
        applyRoblox(); refreshLogins()
        let nc = NSWorkspace.shared.notificationCenter
        // Roblox is an LSUIElement app, so macOS posts no launch or quit notifications for it. The list itself does change.
        watch = NSWorkspace.shared.observe(\.runningApplications) { [weak self] _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.robloxChanged() } }
        }
        nc.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            let pid = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
            MainActor.assumeIsolated {
                guard let self, let pid, !self.gaming, !self.manual.contains(pid), let g = self.groups.first(where: { $0.id == pid }) else { return }
                self.chill(g, false)
            }
        }
        tick()
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        timer?.tolerance = 1
        robloxChanged()
    }

    private func robloxChanged() {
        let on = Roblox.running
        guard on != robloxOn else { return }
        robloxOn = on
        if on { if autoBoost { if boosting { boost(false) }; boost(true, game: true) } }
        else { if gaming { boost(false) }; applyRoblox() }
    }

    /// Rebuilds `groups`: each app or background tool with all of its child processes.
    private func scan() {
        let now = ProcessInfo.processInfo.systemUptime, dt = now - lastTime
        let procs = Sys.procs().filter { $0.uid == getuid() }
        let parent = Dictionary(procs.map { ($0.pid, $0.ppid) }, uniquingKeysWith: { a, _ in a })
        let apps = Dictionary(NSWorkspace.shared.runningApplications.map { ($0.processIdentifier, $0) }, uniquingKeysWith: { a, _ in a })
        var members: [pid_t: [pid_t]] = [:]
        for p in procs {
            var r = p.pid
            while apps[r]?.activationPolicy != .regular, let up = parent[r], up > 1, parent[up] != nil { r = up }
            members[r, default: []].append(p.pid)
        }
        var seen: [pid_t: Double] = [:]
        var fresh = members.compactMap { root, pids -> Group? in
            let path = Sys.path(root)
            if root == getpid() || path.isEmpty || ["/System/", "/usr/libexec/", "/usr/sbin/", "/Library/Apple/"].contains(where: path.hasPrefix) { return nil }
            var cpu = 0.0, mem: UInt64 = 0
            for p in pids {
                guard let u = Sys.usage(p) else { continue }
                seen[p] = u.cpu; mem += u.mem
                if let old = last[p], dt > 0 { cpu += max(0, u.cpu - old) / dt * 100 }
            }
            var name = apps[root]?.localizedName ?? (path as NSString).lastPathComponent
            let words = Set(name.lowercased().split(separator: " ").map(String.init))
            if apps[root] == nil, ["python", "node", "bash", "zsh", "sh", "ruby"].contains(where: name.lowercased().hasPrefix), let f = Sys.script(root) { name = f }
            return Group(id: root, name: name, pids: pids, cpu: cpu, mem: mem, app: apps[root], protected: !keep.isDisjoint(with: words))
        }.sorted { ($0.cpu / 100 + Double($0.mem) / 2e9) > ($1.cpu / 100 + Double($1.mem) / 2e9) }
        if holdOrder {
            let at = Dictionary(groups.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
            fresh.sort { (at[$0.id] ?? .max) < (at[$1.id] ?? .max) }
        }
        groups = fresh
        last = seen; lastTime = now
    }

    func tick() {
        temp = Sys.temperature(); swap = Sys.swapGB; pressure = Sys.pressure
        scan()
        let live = Set(groups.map(\.id))
        chilled.formIntersection(live); manual.formIntersection(live)
        busy = busy.filter { live.contains($0.key) }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        for g in groups {
            if boosting, !gaming, g.id == front, !manual.contains(g.id) { chill(g, false); continue } // the app you're using stays fast
            if chilled.contains(g.id) { chill(g, true); continue } // catches newly spawned children
            if g.protected { continue }
            if boosting { chill(g, true); continue }
            busy[g.id] = g.cpu > 30 && g.id != front ? (busy[g.id] ?? 0) + 1 : 0
            if autoChill, busy[g.id]! >= 3 { chill(g, true) }
        }
        if reportIn > 0 { reportIn -= 1; if reportIn == 0 { report?.after = slowedCPU; report?.apps = chilled.count } }
    }

    func toggle(_ g: Group) {
        let on = !chilled.contains(g.id)
        if on { manual.insert(g.id) } else { manual.remove(g.id); busy[g.id] = -15 } // give it a minute before auto-chill returns
        chill(g, on)
    }
    /// Children inherit background policy and macOS resets it on some apps, so always cover the whole tree.
    private func chill(_ g: Group, _ on: Bool) {
        guard on || chilled.contains(g.id) else { return }
        if !on { scan() }
        for p in on ? g.pids : (groups.first { $0.id == g.id }?.pids ?? g.pids) { Sys.setBackground(p, on) }
        if on { chilled.insert(g.id) } else { chilled.remove(g.id) }
        d.set(!chilled.isEmpty, forKey: "dirty")
    }
    private func warmAll() {
        if !chilled.isEmpty { scan() }
        for g in groups where chilled.contains(g.id) { for p in g.pids { Sys.setBackground(p, false) } }
        chilled = []; manual = []; busy = [:]
        d.set(false, forKey: "dirty")
    }

    private var slowedCPU: Double { groups.filter { chilled.contains($0.id) }.reduce(0) { $0 + $1.cpu } }

    func boost(_ on: Bool, game: Bool = false, show: Bool = false) {
        guard on != boosting else { return }
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || !visible
        let lap = on && show && !still && Overlay.fly(after: Flight.lift)
        flight = flight.flipped(Date.timeIntervalSinceReferenceDate, overlay: lap, instant: still)
        boosting = on; gaming = on && (game || Roblox.running)
        if on {
            if gaming {
                setGameMode(true)
                Task { if let problem = await Display.play(fps: fps, lowRes: lowRes) { note = problem } }
            }
            dismissed = []
            tick()
            // `groups` still holds the CPU use from just before the slowdown.
            report = (chilled.count, slowedCPU, nil); reportIn = 2
        } else {
            Display.restore(); setGameMode(false); warmAll(); report = nil
        }
    }

    /// Big apps worth restarting. Nothing is closed until the user presses the button.
    var heavy: Group? {
        groups.filter { $0.app != nil && !$0.protected && $0.mem > 1_600_000_000 && !dismissed.contains($0.id) }.max { $0.mem < $1.mem }
    }
    func warning(_ g: Group) -> String {
        !browsers.isDisjoint(with: g.name.lowercased().split(separator: " ").map(String.init))
            ? "Tabs come back asleep. Half-typed text, calls and downloads are lost." : "Anything it's working on stops. Save first."
    }
    func restart(_ g: Group) {
        guard let app = g.app, let url = app.bundleURL else { return }
        let was = Double(g.mem) / 1_073_741_824
        restarting.insert(g.id); note = "Closing \(g.name)…"
        app.terminate()
        Task {
            for _ in 0..<60 where !app.isTerminated { try? await Task.sleep(for: .milliseconds(500)) }
            restarting.remove(g.id)
            guard app.isTerminated else { note = "\(g.name) didn't close. It may be asking you something."; return }
            let c = NSWorkspace.OpenConfiguration(); c.activates = false
            guard let new = try? await NSWorkspace.shared.openApplication(at: url, configuration: c) else { note = "\(g.name) closed but didn't reopen."; return }
            note = "\(g.name) is reopening…"
            try? await Task.sleep(for: .seconds(20)); tick()
            guard let n = groups.first(where: { $0.id == new.processIdentifier }) else { return }
            note = String(format: "\(g.name) went from %.1f GB to %.1f GB.", was, Double(n.mem) / 1_073_741_824)
        }
    }
    private func setGameMode(_ on: Bool) {
        d.set(on, forKey: "forcedGameMode")
        GameMode.set(on ? "on" : "auto")
    }
    func applyRoblox() {
        note = Roblox.file == nil ? "Open Roblox once so it creates its settings."
            : Roblox.apply(fps: fps, quality: quality) ? ""
            : Roblox.running ? "Saved. Roblox picks this up after you quit it." : "Couldn't write Roblox settings."
    }
    func play() {
        applyRoblox()
        guard let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Roblox.bundleID) else { note = "Roblox isn't installed."; return }
        NSWorkspace.shared.openApplication(at: u, configuration: .init())
    }
    func restoreRoblox() { note = Roblox.restore() ? "Your old Roblox settings are back." : Roblox.running ? "Quit Roblox first." : "Nothing to restore." }

    func refreshLogins() { Task.detached { let l = LoginItem.all(); await MainActor.run { self.logins = l } } }
    func setLogin(_ i: LoginItem, _ on: Bool) { Task.detached { i.set(on); await self.refreshLogins() } }

    func shutdown() { boost(false); warmAll() }
}
