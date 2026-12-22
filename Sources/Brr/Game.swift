import AppKit
import CGVirtual

enum Roblox {
    static let bundleID = UserDefaults.standard.string(forKey: "gameID") ?? "com.roblox.RobloxPlayer" // `-gameID com.apple.Chess` tests boost without Roblox
    static var running: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty }
    static var file: URL? {
        let dir = URL(fileURLWithPath: NSHomeDirectory() + "/Library/Roblox")
        return (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil))?
            .filter { $0.lastPathComponent.range(of: #"^GlobalBasicSettings_\d+\.xml$"#, options: .regularExpression) != nil }
            .max { $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedAscending }
    }
    static var backup: URL? { file?.appendingPathExtension("brr-backup") }

    static func patched(_ xml: String, fps: Int, quality: Int) -> String {
        let level = 1 + (quality - 1) * 20 / 9 // menu shows 1...10, the engine uses 1...21
        return [("FramerateCap", "\(fps)"), ("SavedQualityLevel", "\(quality)"),
                ("GraphicsQualityLevel", "\(level)"), ("MaxQualityEnabled", "false")].reduce(xml) { s, kv in
            s.replacingOccurrences(of: "(?<=name=\"\(kv.0)\">)[^<]*", with: kv.1, options: .regularExpression)
        }
    }

    /// Roblox rewrites this file when it quits, so it's only touched while Roblox is closed.
    @discardableResult static func apply(fps: Int, quality: Int) -> Bool {
        guard !running, let file, let backup, let xml = try? String(contentsOf: file, encoding: .utf8) else { return false }
        if !FileManager.default.fileExists(atPath: backup.path) {
            do { try FileManager.default.copyItem(at: file, to: backup) } catch { return false }
        }
        let new = patched(xml, fps: fps, quality: quality)
        return new == xml || (try? new.write(to: file, atomically: true, encoding: .utf8)) != nil
    }
    static func restore() -> Bool {
        guard !running, let file, let backup, let d = try? Data(contentsOf: backup) else { return false }
        guard (try? d.write(to: file, options: .atomic)) != nil else { return false }
        try? FileManager.default.removeItem(at: backup)
        return true
    }
}

/// Roblox waits for the screen before every frame, so a 60 Hz panel means 60 FPS. While a game runs, Brr makes a
/// virtual display with a faster clock and lets the real screen mirror it. Nothing inside Roblox is touched.
@MainActor enum Display {
    private static var virtual: CGVirtualDisplay?

    /// Returns a message when it couldn't, nil when it worked or wasn't needed.
    static func play(fps: Int, lowRes: Bool) async -> String? {
        guard virtual == nil else { return nil }
        var ids = [CGDirectDisplayID](repeating: 0, count: 8), n: UInt32 = 0
        guard CGGetOnlineDisplayList(8, &ids, &n) == .success, let now = CGDisplayCopyDisplayMode(CGMainDisplayID()) else { return "Couldn't read your screen." }
        let real = CGMainDisplayID(), panel = max(NSScreen.main?.maximumFramesPerSecond ?? 60, Int(now.refreshRate))
        guard fps > panel || lowRes else { return nil }
        guard n == 1 else { return "Fast frames and low-res need just one screen connected." }
        let w = lowRes ? 1280 : now.width, h = lowRes ? 1280 * now.height / now.width : now.height
        let pw = lowRes ? w : now.pixelWidth, ph = lowRes ? h : now.pixelHeight
        let d = CGVirtualDisplayDescriptor()
        d.queue = .main; d.name = "Brr"; d.vendorID = 0xB44; d.productID = 0x144; d.serialNum = 1
        d.maxPixelsWide = UInt32(pw); d.maxPixelsHigh = UInt32(ph); d.sizeInMillimeters = CGDisplayScreenSize(real)
        let s = CGVirtualDisplaySettings()
        s.hiDPI = pw > w ? 1 : 0
        s.modes = [CGVirtualDisplayMode(width: UInt32(w), height: UInt32(h), refreshRate: Double(max(fps, panel)))]
        guard let v = CGVirtualDisplay(descriptor: d), v.apply(s) else { return "macOS refused the fast display." }
        virtual = v
        // The new display takes a moment to come online; mirroring it earlier silently does nothing.
        for _ in 0..<30 {
            try? await Task.sleep(for: .milliseconds(150))
            guard virtual === v else { return nil }              // the game quit meanwhile
            var c: CGDisplayConfigRef?
            guard CGDisplayIsOnline(v.displayID) != 0, CGBeginDisplayConfiguration(&c) == .success else { continue }
            guard CGConfigureDisplayMirrorOfDisplay(c, real, v.displayID) == .success else { CGCancelDisplayConfiguration(c); continue }
            // .forAppOnly: macOS puts everything back by itself if Brr dies.
            guard CGCompleteDisplayConfiguration(c, .forAppOnly) == .success else { continue }
            try? await Task.sleep(for: .milliseconds(300))
            if CGDisplayMirrorsDisplay(real) == v.displayID { return nil }
        }
        restore()
        return "macOS refused the fast display, so this runs at \(panel) FPS."
    }
    static func restore() {
        guard virtual != nil else { return }
        CGRestorePermanentDisplayConfiguration(); virtual = nil
    }
}

enum GameMode {
    static let tool = "/Applications/Xcode.app/Contents/Developer/usr/bin/gamepolicyctl"
    static var available: Bool { FileManager.default.isExecutableFile(atPath: tool) }
    static func set(_ s: String) { if available { Sys.run(tool, ["game-mode", "set", s]) } }
}
