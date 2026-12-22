import SwiftUI

struct PingStats: Equatable {
    var average = 0.0, wobble = 0.0, lost = 0
    init(_ s: [Double?]) {
        let ok = s.compactMap { $0 }; lost = s.count - ok.count
        guard !ok.isEmpty else { return }
        average = ok.reduce(0, +) / Double(ok.count)
        if ok.count > 1 { wobble = zip(ok, ok.dropFirst()).map { abs($0 - $1) }.reduce(0, +) / Double(ok.count - 1) }
    }
}

enum Net {
    static func milliseconds(_ out: String) -> Double? {
        guard let r = out.range(of: "time=") else { return nil }
        return Double(out[r.upperBound...].prefix { $0.isNumber || $0 == "." })
    }
    static func ping(_ host: String) -> Double? { milliseconds(Sys.run("/sbin/ping", ["-c", "1", "-t", "1", host]).out) }
    static func router() -> String? {
        Sys.run("/sbin/route", ["-n", "get", "default"]).out.split(separator: "\n").first { $0.contains("gateway:") }?
            .split(separator: ":", maxSplits: 1).last.map { $0.trimmingCharacters(in: .whitespaces) }
    }
    /// Bytes per second by pid over one second.
    static func traffic() -> [pid_t: Double] { parse(Sys.run("/usr/bin/nettop", ["-P", "-x", "-d", "-L", "2", "-s", "1", "-J", "bytes_in,bytes_out"]).out) }
    static func parse(_ csv: String) -> [pid_t: Double] {
        // Two samples, each with its own header. The first is a running total, the second is the change.
        var part = 0, r: [pid_t: Double] = [:]
        for l in csv.split(separator: "\n") {
            if l.contains("bytes_in") { part += 1; continue }
            let f = l.split(separator: ",", omittingEmptySubsequences: false)
            guard part == 2, f.count >= 3, let dot = f[0].lastIndex(of: "."), let pid = pid_t(f[0][f[0].index(after: dot)...]) else { continue }
            r[pid] = (Double(f[1]) ?? 0) + (Double(f[2]) ?? 0)
        }
        return r
    }
    static var awdlUp: Bool { Sys.run("/sbin/ifconfig", ["awdl0"]).out.contains("status: active") }
}

@MainActor final class PingModel: ObservableObject {
    static let shared = PingModel()
    @Published var net: [Double?] = []
    @Published var wifi: [Double?] = []
    @Published var hogs: [(group: Group, rate: Double)] = []
    @Published var steady = false
    @Published var before: PingStats?
    @Published var asking = false
    private let flag = "/var/tmp/brr-steady-\(getpid())"     // digits only: this goes into a root shell

    func watch() async {
        let gate = await Task.detached { Net.router() }.value
        Task { while !Task.isCancelled { await hogsNow(); try? await Task.sleep(for: .seconds(6)) } }
        while !Task.isCancelled {
            async let a = Task.detached { Net.ping("1.1.1.1") }.value
            async let b = Task.detached { gate.flatMap(Net.ping) }.value
            let (x, y) = await (a, b)
            guard !Task.isCancelled else { return }
            withAnimation(quick) { net = (net + [x]).suffix(40); wifi = (wifi + [y]).suffix(40) }
            try? await Task.sleep(for: .milliseconds(600))
        }
    }
    func hogsNow() async {
        let t = await Task.detached { Net.traffic() }.value
        hogs = Model.shared.groups.map { g in (g, g.pids.reduce(0) { $0 + (t[$1] ?? 0) }) }.filter { $0.1 > 20_000 }.sorted { $0.1 > $1.1 }
    }
    var verdict: String {
        guard net.count >= 8 else { return "Measuring…" }
        let n = PingStats(net), w = PingStats(wifi)
        if n.average == 0 { return "No answer. Are you online?" }
        if w.average > 12 || w.wobble > 6 { return "Your Wi-Fi is the shaky part. Get closer to the router or plug in a cable." }
        if n.wobble > 12 || n.lost > 2 { return "Your Wi-Fi is fine. The wobble is your internet line." }
        return "Steady. What's left is distance to the game server."
    }
    /// AirDrop's radio link (awdl0) makes Wi-Fi hop channels, which shows up as ping spikes. macOS keeps turning it
    /// back on, so a small root loop holds it down. It ends and restores AirDrop when switched off or when Brr exits.
    func setSteady(_ on: Bool) {
        guard on else { try? FileManager.default.removeItem(atPath: flag); steady = false; before = nil; return }
        guard !asking else { return }
        asking = true; before = PingStats(net)
        FileManager.default.createFile(atPath: flag, contents: nil)
        let loop = "(while /bin/kill -0 \(getpid()) && [ -e \(flag) ]; do /sbin/ifconfig awdl0 down; /bin/sleep 2; done; /sbin/ifconfig awdl0 up) >/dev/null 2>&1 &"
        let script = "do shell script \"\(loop)\" with prompt \"Brr wants to pause AirDrop's radio to steady your ping.\" with administrator privileges"
        Task.detached {
            let ok = Sys.run("/usr/bin/osascript", ["-e", script]).ok
            if ok { sleep(3) }
            let down = ok && !Net.awdlUp
            await MainActor.run {
                self.asking = false; self.steady = down
                if down { self.net = []; self.wifi = [] } else { try? FileManager.default.removeItem(atPath: self.flag); self.before = nil }
                if ok && !down { Model.shared.note = "macOS kept AirDrop's radio on." }
            }
        }
    }
    func stop() { try? FileManager.default.removeItem(atPath: flag) }
}

struct PingTab: View {
    @StateObject private var p = PingModel.shared
    @EnvironmentObject var m: Model
    var body: some View {
        let n = PingStats(p.net), w = PingStats(p.wifi)
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 22) {
                number("\(Int(n.average))", "ms ping"); number("±\(Int(n.wobble))", "ms wobble"); number("\(Int(w.average))", "ms to router")
            }
            HStack(alignment: .bottom, spacing: 3) {
                let top = max(60, p.net.compactMap { $0 }.max() ?? 60)
                ForEach(0..<40, id: \.self) { i in
                    let k = i - (40 - p.net.count), v = k >= 0 ? p.net[k] : nil
                    UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
                        .fill(k < 0 ? ice : v == nil ? berry : v! > 100 ? beak : rgb((0.13, 0.42, 0.74)))
                        .frame(height: k < 0 ? 4 : v.map { max(4, 74 * $0 / top) } ?? 74)
                }
            }
            .frame(height: 74, alignment: .bottom).accessibilityElement().accessibilityLabel("Ping history, average \(Int(n.average)) milliseconds")
            Text(p.verdict).font(chunky(14)).fixedSize(horizontal: false, vertical: true)
            line("Steady Wi-Fi", "Pauses AirDrop and Handoff, which make Wi-Fi ping jump. Asks for your password.") {
                Toggle("Steady Wi-Fi", isOn: Binding(get: { p.steady || p.asking }, set: { p.setSteady($0) })).toggleStyle(.switch).labelsHidden().tint(rgb((0.13, 0.42, 0.74))).disabled(p.asking)
            }
            if let b = p.before, p.steady, p.net.count >= 10 {
                Text("Wobble was ±\(Int(b.wobble)) ms, now ±\(Int(n.wobble)) ms.").font(chunky(14))
            }
            line("Using your internet", p.hogs.isEmpty ? "Nothing big right now." : "Slow one down and your game goes first.") { EmptyView() }
            VStack(spacing: 4) {
                ForEach(p.hogs.prefix(3), id: \.group.id) { h in
                    HStack(spacing: 10) {
                        if let i = h.group.app?.icon { Image(nsImage: i).resizable().frame(width: 24, height: 24) }
                        Text(h.group.name).font(chunky(14)).lineLimit(1)
                        Spacer()
                        Text(String(format: "%.1f Mbps", h.rate * 8 / 1e6)).font(chunky(13, .bold)).monospacedDigit()
                        let cold = m.chilled.contains(h.group.id)
                        Button(cold ? "Slowed" : "Slow") { m.toggle(h.group) }.buttonStyle(Chip(on: cold))
                    }
                }
            }
        }
        .task { await p.watch() }
    }
    func number(_ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(v).font(chunky(34, .black)).monospacedDigit().contentTransition(.numericText())
            Text(l).font(chunky(12, .bold)).foregroundStyle(ink.opacity(0.75))
        }.accessibilityElement(children: .combine)
    }
}
