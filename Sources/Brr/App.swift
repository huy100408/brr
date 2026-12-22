import SwiftUI

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ n: Notification) {
        MainActor.assumeIsolated { Model.shared.start() }
        NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main) { n in
            MainActor.assumeIsolated {
                guard let w = n.object as? NSWindow, w === Overlay.main else { return }
                Model.shared.visible = w.occlusionState.contains(.visible)
            }
        }
    }
    func applicationWillTerminate(_ n: Notification) { MainActor.assumeIsolated { PingModel.shared.stop(); Model.shared.shutdown() } }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { false }
}

@main struct Main {
    static func main() {
        let a = CommandLine.arguments
        if a.contains("--selftest") { selftest() }
        else if let i = a.firstIndex(of: "--frames"), i + 1 < a.count { MainActor.assumeIsolated { frames(a[i + 1]) } }
        else if let i = a.firstIndex(of: "--icon"), i + 1 < a.count { MainActor.assumeIsolated { icon(a[i + 1]) } }
        else { BrrApp.main() }
    }
}

struct BrrApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    @ObservedObject var m = Model.shared
    var body: some Scene {
        Window("Brr", id: "main") { Root().environmentObject(m) }
            .windowStyle(.hiddenTitleBar).windowResizability(.contentSize)
        MenuBarExtra {
            Text(m.boosting ? "Boost is on" : "\(m.chilled.count) apps slowed down")
            Button(m.boosting ? "Stop boost" : "Boost") { m.boost(!m.boosting) }
            Button("Play Roblox") { m.play() }
            Divider()
            OpenButton()
            Button("Quit Brr") { NSApp.terminate(nil) }
        } label: { Text(m.temp.map { "\(Int($0))°" } ?? "Brr") }
    }
}
struct OpenButton: View {
    @Environment(\.openWindow) var open
    var body: some View { Button("Open Brr") { open(id: "main"); NSApp.activate() } }
}

/// A click-through window over the whole screen, alive only while the penguin does its lap.
@MainActor enum Overlay {
    static var main: NSWindow? { NSApp.windows.first { $0.identifier?.rawValue.hasPrefix("main") == true } }
    private static var panel: NSPanel?
    static func fly(after delay: Double) -> Bool {
        guard panel == nil, let w = main, w.isVisible, let scr = w.screen else { return false }
        let feet = SceneArt.feet(Root.scene)
        let from = CGPoint(x: w.frame.minX - scr.frame.minX + feet.x, y: scr.frame.maxY - w.frame.maxY + feet.y - 90)
        let p = NSPanel(contentRect: scr.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.ignoresMouseEvents = true
        p.level = .statusBar; p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; p.isReleasedWhenClosed = false
        let lap = Lap(from: from, size: scr.frame.size), t0 = Date.timeIntervalSinceReferenceDate + delay
        p.contentView = NSHostingView(rootView: TimelineView(.animation) { c in
            Canvas { g, _ in let t = c.date.timeIntervalSinceReferenceDate - t0; if t >= 0 { lap.draw(g, t) } }
        }.ignoresSafeArea().accessibilityHidden(true))
        p.setFrame(scr.frame, display: true); p.orderFrontRegardless(); panel = p
        DispatchQueue.main.asyncAfter(deadline: .now() + delay + Lap.total) { panel?.close(); panel = nil }
        return true
    }
}

func chunky(_ s: CGFloat, _ w: Font.Weight = .heavy) -> Font { .system(size: s, weight: w, design: .rounded) }
let bouncy = Animation.spring(duration: 0.35, bounce: 0.3), quick = Animation.spring(duration: 0.25, bounce: 0.1)

/// A slab that really presses down.
struct Slab: ButtonStyle {
    var color = berry, edge = rgb((0.58, 0.09, 0.22)), text = Color.white, depth = 5.0
    func makeBody(configuration c: Configuration) -> some View {
        c.label.foregroundStyle(text)
            .background(color, in: .rect(cornerRadius: 18, style: .continuous))
            .offset(y: c.isPressed ? depth - 1 : 0)
            .background(edge, in: .rect(cornerRadius: 18, style: .continuous).offset(y: depth))
            .padding(.bottom, depth)
            .animation(c.isPressed ? .easeOut(duration: 0.06) : bouncy, value: c.isPressed)
            .contentShape(.rect)
    }
}
struct Chip: ButtonStyle {
    var on = false
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(chunky(12)).foregroundStyle(on ? .white : ink).padding(.horizontal, 11).padding(.vertical, 6)
            .background(on ? rgb((0.13, 0.42, 0.74)) : ice, in: .capsule)
            .scaleEffect(c.isPressed ? 0.93 : 1).animation(quick, value: c.isPressed).animation(quick, value: on)
    }
}

struct Root: View {
    static let scene = CGSize(width: 410, height: 640), size = CGSize(width: 900, height: 640)
    @EnvironmentObject var m: Model
    @Environment(\.accessibilityReduceMotion) var still
    @Environment(\.controlActiveState) var active
    @State private var tab = 0
    @State private var look = CGSize.zero
    @State private var settled = true
    @State private var inside = false             // idle motion only runs while the pointer is here
    @Namespace private var ns

    var heat: Double { clamp(((m.temp ?? 45) - 42) / 50) }
    var mood: String {
        if m.gaming { return "Game on. Everything else waits." }
        if m.boosting { return "Boosting whatever you're using." }
        return switch heat { case ..<0.3: "Nice and frosty."; case ..<0.6: "Getting toasty."; case ..<0.8: "My ice is melting!"; default: "Way too hot!" }
    }

    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                TimelineView(.animation(minimumInterval: settled ? 1.0 / 20 : 1.0 / 60, paused: !m.visible || still || (settled && (active == .inactive || !inside)))) { c in
                    Art(heat: heat, flight: m.flight, look: look, poke: m.poke, now: c.date.timeIntervalSinceReferenceDate)
                        .animation(.easeInOut(duration: 1.5), value: heat)
                }
                .onContinuousHover { p in
                    if case .active(let q) = p { look = CGSize(width: clamp((q.x - Self.scene.width / 2) / 160, -1, 1), height: clamp((q.y - 300) / 200, -1, 1)) } else { look = .zero }
                }
                .onTapGesture { if !still { m.poke = Date.timeIntervalSinceReferenceDate } }
                VStack(alignment: .leading, spacing: 0) {
                    Text(m.temp.map { "\(Int($0))°" } ?? "--°").font(chunky(80, .black)).monospacedDigit().contentTransition(.numericText())
                        .animation(quick, value: m.temp.map(Int.init))
                    Text(mood).font(chunky(18)).id(mood).transition(.blurReplace)
                    Spacer()
                    Button { m.boost(!m.boosting, show: true) } label: {
                        Text(m.boosting ? "Land" : "Boost").font(chunky(30, .black)).contentTransition(.interpolate)
                            .frame(maxWidth: .infinity).padding(.vertical, 15)
                    }
                    .buttonStyle(m.boosting ? Slab(color: .white, edge: ice, text: ink, depth: 7) : Slab(depth: 7))
                    .accessibilityHint("Slows background apps so the one you're using gets the fast cores")
                }
                .foregroundStyle(m.boosting ? .white : ink)
                .animation(.easeInOut(duration: 0.8).delay(m.boosting ? 0.8 : 0.1), value: m.boosting)
                .animation(quick, value: mood)
                .padding(.horizontal, 30).padding(.top, 42).padding(.bottom, 26)
            }
            .frame(width: Self.scene.width).clipped()

            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 17) { ForEach(Array(["Mac", "Roblox", "Ping", "Storage", "Startup"].enumerated()), id: \.0) { i, t in tabButton(t, i) } }
                SwiftUI.Group { switch tab { case 0: MacTab(); case 1: RobloxTab(); case 2: PingTab(); case 3: StorageTab(); default: StartupTab() } }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .transition(still ? .opacity : .asymmetric(insertion: .offset(y: 14).combined(with: .opacity), removal: .opacity.animation(.easeOut(duration: 0.08))))
                    .id(tab)
                if !m.note.isEmpty {
                    Text(m.note).font(chunky(13, .bold)).padding(.horizontal, 14).padding(.vertical, 9).background(ice, in: .rect(cornerRadius: 12))
                        .transition(.offset(y: 12).combined(with: .opacity))
                }
            }
            .animation(quick, value: m.note)
            .padding(.horizontal, 30).padding(.top, 40).padding(.bottom, 22)
            .frame(width: Self.size.width - Self.scene.width).frame(maxHeight: .infinity).background(snow)
        }
        .foregroundStyle(ink).tint(berry).environment(\.colorScheme, .light)
        .frame(maxHeight: .infinity).ignoresSafeArea()
        .frame(width: Self.size.width, height: Self.size.height)
        .onHover { inside = $0 }
        .task(id: m.poke) { settled = false; try? await Task.sleep(for: .seconds(2)); if !Task.isCancelled { settled = true } }
        .task(id: m.flight) { settled = false; try? await Task.sleep(for: .seconds(5)); if !Task.isCancelled { settled = true } }
        .task(id: m.note) { if !m.note.isEmpty { try? await Task.sleep(for: .seconds(30)); if !Task.isCancelled { m.note = "" } } }
    }
    func tabButton(_ t: String, _ i: Int) -> some View {
        Button { withAnimation(bouncy) { tab = i } } label: {
            Text(t).font(chunky(20, .black)).fixedSize().foregroundStyle(ink.opacity(tab == i ? 1 : 0.6)).padding(.bottom, 9)
                .overlay(alignment: .bottom) { if tab == i { Capsule().fill(beak).frame(height: 6).matchedGeometryEffect(id: "tab", in: ns) } }
        }.buttonStyle(.plain).accessibilityAddTraits(tab == i ? .isSelected : [])
    }
}

struct Art: View, Animatable {
    var heat: Double
    let flight: Flight, look: CGSize, poke: Double, now: Double
    var animatableData: Double { get { heat } set { heat = newValue } }
    var body: some View {
        Canvas { g, s in SceneArt(heat: heat, flight: flight, look: look, poke: poke).draw(g, s, now) }.accessibilityHidden(true)
    }
}

struct MacTab: View {
    @EnvironmentObject var m: Model
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let r = m.report {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(r.apps) apps slowed down").font(chunky(19, .black)).contentTransition(.numericText())
                    Text(r.after.map { "They used \(Int(r.before))% of a core. Now \(Int($0))%." } ?? "Measuring the difference…").font(chunky(13, .semibold)).contentTransition(.opacity)
                }.transition(.asymmetric(insertion: .offset(y: -10).combined(with: .opacity).animation(bouncy.delay(0.15)), removal: .opacity.animation(.easeOut(duration: 0.1))))
            }
            if m.boosting, let g = m.heavy {
                VStack(alignment: .leading, spacing: 9) {
                    Text("\(g.name) is holding \(gb(g.mem)) GB").font(chunky(17, .black))
                    Text(m.warning(g)).font(chunky(13, .semibold)).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 14) {
                        Button { m.restart(g) } label: { Text(m.restarting.contains(g.id) ? "Restarting…" : "Restart \(g.name)").font(chunky(14)).padding(.horizontal, 16).padding(.vertical, 9) }
                            .buttonStyle(Slab(depth: 4)).disabled(m.restarting.contains(g.id))
                        Button("Leave it") { withAnimation(quick) { _ = m.dismissed.insert(g.id) } }.buttonStyle(.plain).font(chunky(14)).underline()
                    }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(rgb((1, 0.89, 0.66)), in: .rect(cornerRadius: 18, style: .continuous))
                .transition(.asymmetric(insertion: .scale(scale: 0.95).combined(with: .opacity).animation(bouncy.delay(0.22)), removal: .opacity.animation(.easeOut(duration: 0.1))))
            }
            line("Heaviest right now", "Memory is \(m.pressure > 2 ? "full" : m.pressure > 1 ? "tight" : "okay"). \(String(format: "%.1f", m.swap)) GB spilled to disk.") { EmptyView() }
            VStack(spacing: 4) {
                ForEach(m.groups.prefix(m.boosting ? 4 : 7)) { g in AppRow(g: g) }
            }
            .onHover { m.holdOrder = $0 }
            .animation(quick, value: m.groups.prefix(7).map(\.id))
            Spacer(minLength: 0)
            line("Auto-chill", "Slows background apps that hog the chip. Click one and it's fast again.") { flip("Auto-chill", $m.autoChill) }
        }.animation(bouncy, value: m.boosting).animation(quick, value: m.report?.after)
    }
}

struct AppRow: View {
    @EnvironmentObject var m: Model
    let g: Group
    var cold: Bool { m.chilled.contains(g.id) }
    var body: some View {
        HStack(spacing: 10) {
            if let i = g.app?.icon { Image(nsImage: i).resizable().frame(width: 24, height: 24) }
            else { Image(systemName: "gearshape.fill").foregroundStyle(ink.opacity(0.6)).frame(width: 24, height: 24) }
            Text(g.name).font(chunky(14)).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
            Text("\(Int(g.cpu))%").font(chunky(13, .bold)).monospacedDigit().contentTransition(.numericText()).frame(width: 46, alignment: .trailing)
            Text("\(gb(g.mem)) GB").font(chunky(13, .bold)).monospacedDigit().contentTransition(.numericText()).frame(width: 62, alignment: .trailing).padding(.trailing, 6)
            Button { m.toggle(g) } label: {
                HStack(spacing: 4) { Image(systemName: "snowflake").rotationEffect(.degrees(cold ? 180 : 0)); Text(cold ? "Slowed" : "Slow") }.frame(width: 66)
            }.buttonStyle(Chip(on: cold)).accessibilityLabel(cold ? "Speed up \(g.name)" : "Slow down \(g.name)")
        }
        .padding(.vertical, 5).animation(bouncy, value: cold).animation(quick, value: Int(g.cpu))
    }
}

struct RobloxTab: View {
    @EnvironmentObject var m: Model
    let hz = NSScreen.screens.first { $0.localizedName != "Brr" }?.maximumFramesPerSecond ?? 60
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Button { m.play() } label: { Text("Play Roblox").font(chunky(21, .black)).frame(maxWidth: .infinity).padding(.vertical, 13) }.buttonStyle(Slab())
            line("Graphics", "Roblox quality bar. 1 is fastest.") { Stepper(value: $m.quality, in: 1...10) { big("\(m.quality)") }.accessibilityValue("\(m.quality)") }
            line("FPS limit", m.fps > hz ? "Runs \(m.fps) on your \(hz) Hz screen with a virtual fast display. Quicker controls, more heat." : "Matches your screen. Coolest choice.") {
                Picker("FPS limit", selection: $m.fps) { ForEach([60, 120, 144, 240], id: \.self) { Text("\($0)").tag($0) } }.pickerStyle(.menu).labelsHidden().frame(width: 80)
            }
            line("Low-res screen", "Blurry, but cooler. Only worth it if a game still lags.") { flip("Low-res screen", $m.lowRes) }
            line("Boost with Roblox", "Starts when Roblox opens, stops when it quits. Turns on macOS Game Mode too.") { flip("Boost with Roblox", $m.autoBoost) }
            Spacer(minLength: 0)
            Button("Put my old Roblox settings back") { m.restoreRoblox() }.buttonStyle(.plain).font(chunky(13)).underline()
        }
    }
    func big(_ t: String) -> some View { Text(t).font(chunky(24, .black)).monospacedDigit().contentTransition(.numericText()).animation(quick, value: t).frame(width: 34) }
}

struct StartupTab: View {
    @EnvironmentObject var m: Model
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            line("Open Brr at login", "It sits in the menu bar with the temperature.") { flip("Open Brr at login", $m.atLogin) }
            line("Everything else", "These start with your Mac. Switch off what you don't need.") { EmptyView() }
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(m.logins) { i in
                        HStack {
                            Text(i.id).font(chunky(14, .bold)).lineLimit(1).truncationMode(.middle)
                            if i.broken { Text("app is gone").font(chunky(12)).foregroundStyle(berry) }
                            Spacer()
                            flip(i.id, Binding(get: { i.enabled }, set: { m.setLogin(i, $0) }))
                        }
                    }
                }
            }.scrollIndicators(.never)
        }
    }
}

func gb(_ b: UInt64) -> String { String(format: "%.1f", Double(b) / 1_073_741_824) }
func flip(_ label: String, _ b: Binding<Bool>) -> some View { Toggle(label, isOn: b).toggleStyle(.switch).labelsHidden().tint(rgb((0.13, 0.42, 0.74))) }
func line<C: View>(_ t: String, _ sub: String, @ViewBuilder _ c: () -> C) -> some View {
    HStack {
        VStack(alignment: .leading, spacing: 2) {
            Text(t).font(chunky(17, .black))
            Text(sub).font(chunky(13, .semibold)).foregroundStyle(ink.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 14); c()
    }
}

/// `Brr --frames DIR` renders the animation as stills, so motion can be checked without filming the screen.
@MainActor func savePNG(_ v: some View, _ path: String, scale: CGFloat = 1) {
    let r = ImageRenderer(content: v); r.scale = scale
    guard let c = r.cgImage, let d = NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:]) else { fatalError("render \(path)") }
    try! d.write(to: URL(fileURLWithPath: path))
}
@MainActor func frames(_ dir: String) {
    let up = Flight(up: true, since: 1), fps = 25.0
    let down = up.flipped(7, overlay: false, instant: false)
    for i in 0..<Int(10 * fps) {
        let t = Double(i) / fps
        savePNG(Art(heat: 0.15, flight: t < 1 ? Flight() : t < 7 ? up : down, look: .zero, poke: -100, now: t)
            .frame(width: Root.scene.width, height: Root.scene.height), String(format: "%@/%03d.png", dir, i))
    }
}
@MainActor func icon(_ dir: String) {
    let art = Canvas { g, s in
        let k = s.width / 1024
        g.scaleBy(x: k, y: k)
        let tile = Path(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerRadius: 186, style: .continuous)
        g.drawLayer { l in l.addFilter(.shadow(color: .black.opacity(0.3), radius: 14, y: 12)); l.fill(tile, with: .color(.white)) }
        g.clip(to: tile)
        g.fill(tile, with: .linearGradient(Gradient(colors: [rgb((0.10, 0.10, 0.34)), rgb((0.42, 0.62, 0.98))]), startPoint: CGPoint(x: 0, y: 100), endPoint: CGPoint(x: 0, y: 924)))
        for (x, y, r) in [(210.0, 250.0, 9.0), (800, 210, 12), (850, 430, 8), (165, 640, 9), (300, 170, 7), (690, 160, 7)] {
            g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(0.85)))
        }
        for i in 0..<9 {
            let x = 130 + Double(i) * 96, r = 80 + 46 * hash(i + 5)
            g.fill(Path(ellipseIn: CGRect(x: x - r, y: 900 - r * 0.8, width: 2 * r, height: 2 * r)), with: .color(.white))
        }
        var o = Pose(); o.goggles = 1; o.flame = 0.8; o.wind = 0.8; o.flap = 38; o.rot = 0.14
        drawPenguin(g, at: CGPoint(x: 500, y: 758), scale: 2.95, pose: o, time: 0.4)
    }
    for n in [16, 32, 128, 256, 512] {
        for x in [1, 2] { savePNG(art.frame(width: CGFloat(n), height: CGFloat(n)), "\(dir)/icon_\(n)x\(n)\(x == 2 ? "@2x" : "").png", scale: CGFloat(x)) }
    }
}

func selftest() {
    let x = Roblox.patched("<int name=\"FramerateCap\">-1</int><int name=\"GraphicsQualityLevel\">21</int><token name=\"SavedQualityLevel\">10</token>", fps: 144, quality: 1)
    precondition(x == "<int name=\"FramerateCap\">144</int><int name=\"GraphicsQualityLevel\">1</int><token name=\"SavedQualityLevel\">1</token>", x)
    precondition(Roblox.patched("<int name=\"GraphicsQualityLevel\">1</int>", fps: 60, quality: 10).contains(">21<"))
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/yes"); p.standardOutput = FileHandle.nullDevice; try! p.run()
    let pid = p.processIdentifier
    func pri() -> Int { sleep(1); return Int(Sys.run("/bin/ps", ["-o", "pri=", "-p", "\(pid)"]).out.trimmingCharacters(in: .whitespacesAndNewlines)) ?? -1 }
    precondition(Sys.setBackground(pid, true)); let bg = pri() == 4
    precondition(Sys.setBackground(pid, false)); let fg = pri() > 4
    precondition(Sys.procs().contains { $0.pid == pid && $0.ppid == getpid() }); p.terminate()
    precondition(Sys.usage(getpid())!.mem > 0)
    print("bg/restore:", bg, fg, "| temp:", Sys.temperature() ?? -1, "| swap GB:", Sys.swapGB, "| pressure:", Sys.pressure, "| login items:", LoginItem.all().count)
    precondition(bg && fg)
    // Cleaning: takes junk, leaves running apps, Apple's caches, real files and link targets alone.
    let fm = FileManager.default, home = NSTemporaryDirectory() + "brr-test-\(getpid())"
    func put(_ f: String) { let u = URL(fileURLWithPath: home + "/" + f); try! fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try! Data(count: 6_000_000).write(to: u) }
    let gone = ["Library/Caches/com.old.app/x", "Library/Developer/Xcode/DerivedData/A/x"]
    let kept = ["Documents/x", "Library/Caches/com.live.app/x", "Library/Caches/zen/x", "Library/Caches/com.apple.Safari/x", "Library/Application Support/x"]
    (gone + kept).forEach(put)
    try! fm.createSymbolicLink(atPath: home + "/Library/Caches/com.old.app/link", withDestinationPath: home + "/Documents")
    let junk = Junk.find(home: home, running: ["com.live.app", "app.zen-browser.zen"])
    precondition(junk.reduce(0) { $0 + $1.clean() } >= 12_000_000)
    for f in gone { precondition(!fm.fileExists(atPath: home + "/" + f), f) }
    for f in kept { precondition(fm.fileExists(atPath: home + "/" + f), f) }
    try! fm.removeItem(atPath: home)
    precondition(Net.milliseconds("64 bytes from 1.1.1.1: icmp_seq=0 ttl=57 time=25.250 ms") == 25.25)
    precondition(PingStats([10, 20, nil, 10]).wobble == 10 && PingStats([10, nil]).lost == 1)
    precondition(Net.parse(",bytes_in,bytes_out,\na.b.12,900,900,\n,bytes_in,bytes_out,\na.b.12,5,7,\n") == [12: 12])
    print("selftest ok")
}
