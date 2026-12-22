import AppKit
import IOKit

// Private IOKit calls: the only unprivileged way to read Apple Silicon die temperature.
@_silgen_name("IOHIDEventSystemClientCreate") private func hidCreate(_ a: CFAllocator?) -> Unmanaged<AnyObject>?
@_silgen_name("IOHIDEventSystemClientSetMatching") private func hidMatch(_ c: AnyObject, _ d: CFDictionary) -> Int32
@_silgen_name("IOHIDEventSystemClientCopyServices") private func hidServices(_ c: AnyObject) -> Unmanaged<CFArray>?
@_silgen_name("IOHIDServiceClientCopyProperty") private func hidProp(_ s: AnyObject, _ k: CFString) -> Unmanaged<AnyObject>?
@_silgen_name("IOHIDServiceClientCopyEvent") private func hidEvent(_ s: AnyObject, _ t: Int64, _ o: Int32, _ ts: Int64) -> Unmanaged<AnyObject>?
@_silgen_name("IOHIDEventGetFloatValue") private func hidFloat(_ e: AnyObject, _ f: Int32) -> Double

struct Proc { let pid: pid_t, ppid: pid_t, uid: uid_t }

enum Sys {
    private static let hid: AnyObject? = {
        guard let c = hidCreate(kCFAllocatorDefault)?.takeRetainedValue() else { return nil }
        _ = hidMatch(c, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
        return c
    }()

    /// Hottest chip sensor in °C, nil when the sensors are unavailable.
    static func temperature() -> Double? {
        guard let hid, let list = hidServices(hid)?.takeRetainedValue() as? [AnyObject] else { return nil }
        return list.compactMap { s -> Double? in
            guard let n = hidProp(s, "Product" as CFString)?.takeRetainedValue() as? String,
                  n.contains("tdie") || n.contains("MTR Temp"),
                  let e = hidEvent(s, 15, 0, 0)?.takeRetainedValue() else { return nil }
            let v = hidFloat(e, 15 << 16)
            return (10...125).contains(v) ? v : nil
        }.max()
    }

    static func procs() -> [Proc] {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL], len = 0
        guard sysctl(&mib, 3, nil, &len, nil, 0) == 0 else { return [] }
        len += 32 * MemoryLayout<kinfo_proc>.stride
        var buf = [kinfo_proc](repeating: kinfo_proc(), count: len / MemoryLayout<kinfo_proc>.stride)
        guard sysctl(&mib, 3, &buf, &len, nil, 0) == 0 else { return [] }
        return buf.prefix(len / MemoryLayout<kinfo_proc>.stride).map {
            Proc(pid: $0.kp_proc.p_pid, ppid: $0.kp_eproc.e_ppid, uid: $0.kp_eproc.e_ucred.cr_uid)
        }
    }

    private static let tick: Double = {
        var t = mach_timebase_info(); mach_timebase_info(&t)
        return Double(t.numer) / Double(t.denom) / 1e9
    }()

    /// CPU seconds used so far, and real memory footprint in bytes.
    static func usage(_ pid: pid_t) -> (cpu: Double, mem: UInt64)? {
        var r = rusage_info_v2()
        let ok = withUnsafeMutablePointer(to: &r) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) }
        }
        return ok == 0 ? (Double(r.ri_user_time + r.ri_system_time) * tick, r.ri_phys_footprint) : nil
    }

    static func path(_ pid: pid_t) -> String {
        var b = [CChar](repeating: 0, count: 4096)
        return proc_pidpath(pid, &b, 4096) > 0 ? String(cString: b) : ""
    }

    /// "Python" says nothing; "Python: brobuddy_server" does.
    static func script(_ pid: pid_t) -> String? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid], n = 0
        guard sysctl(&mib, 3, nil, &n, nil, 0) == 0, n > 4 else { return nil }
        var b = [UInt8](repeating: 0, count: n)
        guard sysctl(&mib, 3, &b, &n, nil, 0) == 0, n > 4 else { return nil }
        let argc = Int(b[0]) | Int(b[1]) << 8
        // Layout: argc, exec path, padding, argv..., environment. Never read past argv.
        let args = b[4..<n].split(separator: 0).prefix(argc + 1).dropFirst(2).map { String(decoding: $0, as: UTF8.self) }
        return args.first { !$0.hasPrefix("-") }.map { ($0 as NSString).lastPathComponent }
    }

    static func value<T: BitwiseCopyable>(_ name: String, _ initial: T) -> T {
        var v = initial, n = MemoryLayout<T>.size
        sysctlbyname(name, &v, &n, nil, 0)
        return v
    }
    static var swapGB: Double { Double(value("vm.swapusage", xsw_usage()).xsu_used) / 1_073_741_824 }
    static var pressure: Int32 { value("kern.memorystatus_vm_pressure_level", 1) }

    /// Background policy = efficiency cores, low I/O priority. Same as `taskpolicy -b/-B`; fully reversible.
    @discardableResult static func setBackground(_ pid: pid_t, _ on: Bool) -> Bool {
        setpriority(PRIO_DARWIN_PROCESS, id_t(pid), on ? PRIO_DARWIN_BG : 0) == 0
    }

    @discardableResult static func run(_ tool: String, _ args: [String]) -> (ok: Bool, out: String) {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: tool); p.arguments = args
        p.standardOutput = pipe; p.standardError = pipe
        do { try p.run() } catch { return (false, error.localizedDescription) }
        let d = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus == 0, String(decoding: d, as: UTF8.self))
    }
}

struct LoginItem: Identifiable {
    let id: String, path: String, broken: Bool
    var enabled: Bool

    static func all() -> [LoginItem] {
        let dir = NSHomeDirectory() + "/Library/LaunchAgents/"
        let off = Sys.run("/bin/launchctl", ["print-disabled", "gui/\(getuid())"]).out
        return ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).compactMap { f in
            guard f.hasSuffix(".plist"), let d = NSDictionary(contentsOfFile: dir + f), let label = d["Label"] as? String,
                  let exe = d["Program"] as? String ?? (d["ProgramArguments"] as? [String])?.first else { return nil }
            return LoginItem(id: label, path: dir + f,
                             broken: exe.hasPrefix("/") && !FileManager.default.fileExists(atPath: exe),
                             enabled: !off.contains("\"\(label)\" => disabled") && !off.contains("\"\(label)\" => true"))
        }.sorted { ($0.broken ? 0 : 1, $0.id) < ($1.broken ? 0 : 1, $1.id) }
    }

    @discardableResult func set(_ on: Bool) -> Bool {
        let dom = "gui/\(getuid())"
        let ok = Sys.run("/bin/launchctl", [on ? "enable" : "disable", "\(dom)/\(id)"]).ok
        _ = on ? Sys.run("/bin/launchctl", ["bootstrap", dom, path]) : Sys.run("/bin/launchctl", ["bootout", "\(dom)/\(id)"])
        return ok
    }
}
