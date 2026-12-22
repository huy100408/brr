import SwiftUI

/// Only things that apps rebuild or download again. Documents, photos and app data are never listed.
struct Junk: Identifiable {
    let id: String, detail: String, paths: [String]
    var bytes: Int64 = 0, on = true

    static func find(home: String, running: Set<String>) -> [Junk] {
        let fm = FileManager.default, lib = home + "/Library/"
        func kids(_ p: String) -> [String] { (try? fm.contentsOfDirectory(atPath: p))?.map { p + "/" + $0 } ?? [] }
        let packages = ["Homebrew", "pip", "bun", "node-gyp", "electron", "electron-builder", "ms-playwright", "camoufox", "Yarn", "go-build", "CocoaPods"]
        let caches = kids(lib + "Caches").filter { p in
            let n = (p as NSString).lastPathComponent.lowercased()
            if packages.contains(where: { $0.lowercased() == n }) { return false }
            if n.hasPrefix("com.apple.") { return n.hasPrefix("com.apple.swiftui.drag-") } // leftovers of dragged files
            return !running.contains { $0 == n || $0.hasPrefix(n + ".") || $0.split(separator: ".").contains(Substring(n)) }
        }
        var all = [
            Junk(id: "App caches", detail: "Closed apps only. They rebuild it.", paths: caches),
            Junk(id: "Developer downloads", detail: "npm, pip, Homebrew and test browsers.",
                 paths: packages.map { lib + "Caches/" + $0 } + [home + "/.npm/_cacache"]),
            Junk(id: "Xcode builds", detail: "The next build takes longer.", paths: kids(lib + "Developer/Xcode/DerivedData")),
            Junk(id: "Old iPhone support files", detail: "Xcode copies them again when needed.", paths: kids(lib + "Developer/Xcode/iOS DeviceSupport")),
            Junk(id: "Logs", detail: "Old reports from apps.", paths: kids(lib + "Logs")),
        ]
        if !running.contains("com.roblox.robloxstudio") {
            all.append(Junk(id: "Roblox Studio installer", detail: "Left over from the last update.",
                            paths: [lib + "Roblox/RobloxStudioApp.zip", lib + "Roblox/UnzippedBundle"]))
        }
        return all.compactMap { j in
            var j = j; let paths = j.paths.filter { fm.fileExists(atPath: $0) }
            j = Junk(id: j.id, detail: j.detail, paths: paths, bytes: size(paths))
            return j.bytes > 5_000_000 ? j : nil
        }.sorted { $0.bytes > $1.bytes }
    }
    static func size(_ paths: [String]) -> Int64 {
        guard !paths.isEmpty else { return 0 }
        return Sys.run("/usr/bin/du", ["-skP"] + paths).out.split(separator: "\n").reduce(0) { $0 + (Int64($1.prefix { $0.isNumber }) ?? 0) * 1024 }
    }
    /// Returns bytes really gone. removeItem deletes links, never what they point to.
    func clean() -> Int64 {
        for p in paths { try? FileManager.default.removeItem(atPath: p) }
        return max(0, bytes - Self.size(paths.filter { FileManager.default.fileExists(atPath: $0) }))
    }
}

@MainActor final class StorageModel: ObservableObject {
    static let shared = StorageModel()
    @Published var junk: [Junk]?
    @Published var busy = false
    @Published var freed: Int64?
    @Published var free: Int64 = 0

    func disk() {
        free = (try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? 0
    }
    private var running: Set<String> { Set(NSWorkspace.shared.runningApplications.flatMap { [$0.bundleIdentifier, $0.localizedName].compactMap { $0?.lowercased() } }) }
    func scan() {
        guard !busy else { return }
        busy = true; let r = running
        Task.detached {
            let j = Junk.find(home: NSHomeDirectory(), running: r)
            await MainActor.run { withAnimation(bouncy) { self.junk = j; self.busy = false }; self.disk() }
        }
    }
    func clean() {
        guard !busy, let picked = junk?.filter(\.on) else { return }
        busy = true; let r = running
        Task.detached {
            let n = picked.reduce(Int64(0)) { $0 + $1.clean() }
            let left = Junk.find(home: NSHomeDirectory(), running: r)
            await MainActor.run { withAnimation(bouncy) { self.freed = n; self.junk = left; self.busy = false }; self.disk(); Model.shared.poke = Date.timeIntervalSinceReferenceDate }
        }
    }
}

struct StorageTab: View {
    @StateObject private var s = StorageModel.shared
    @State private var asking = false
    private var picked: Int64 { s.junk?.filter(\.on).reduce(0) { $0 + $1.bytes } ?? 0 }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            line(s.freed.map { "\(size($0)) cleaned" } ?? "\(size(s.free)) free", "Only files your apps can make again. Your own files are never listed.") { EmptyView() }
            if let junk = s.junk {
                if junk.isEmpty { Text("Nothing worth cleaning.").font(chunky(15)) }
                VStack(spacing: 13) {
                    ForEach(junk) { j in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(j.id).font(chunky(15))
                                Text(j.detail).font(chunky(12, .semibold)).foregroundStyle(ink.opacity(0.75))
                            }
                            Spacer()
                            Text(size(j.bytes)).font(chunky(14, .bold)).monospacedDigit()
                            flip(j.id, Binding(get: { j.on }, set: { v in if let i = s.junk?.firstIndex(where: { $0.id == j.id }) { s.junk?[i].on = v } }))
                        }.transition(.opacity)
                    }
                }.disabled(s.busy)
            }
            Spacer(minLength: 0)
            Button { if s.junk == nil { s.scan() } else { asking = true } } label: {
                Text(s.busy ? "Working…" : s.junk == nil ? "Look for junk" : "Clean \(size(picked))").font(chunky(19, .black))
                    .contentTransition(.numericText()).frame(maxWidth: .infinity).padding(.vertical, 12)
            }
            .buttonStyle(Slab()).disabled(s.busy || (s.junk != nil && picked == 0))
            .confirmationDialog("Delete \(size(picked)) for good?", isPresented: $asking) {
                Button("Delete", role: .destructive) { s.clean() }
            } message: { Text("This skips the Trash. Apps rebuild or download these files when they need them.") }
        }
        .onAppear { s.disk() }
    }
}
func size(_ b: Int64) -> String { b >= 1_000_000_000 ? String(format: "%.1f GB", Double(b) / 1e9) : "\(b / 1_000_000) MB" }
