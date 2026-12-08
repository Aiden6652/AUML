//  AUML/Sources/JIT/ProcessLauncher.swift
//  启动 AU 并拿到它的 PID。StikJIT 要 attach 的是 AU（另一个进程），
//  不是 AUML 自己——所以不需要 helper/XPC，host 直接 attach 即可。
//  （此前 ARCHITECTURE 里的「自 attach 死锁」只针对「进程 attach 自己」，
//   本 App 是调试器、AU 是被调试者，不存在该问题。）

import Foundation
#if canImport(Darwin)
import Darwin
#endif

#if canImport(UIKit)
import UIKit
#endif

public enum LauncherError: LocalizedError {
    case openFailed(String)
    case processNotFound(String)

    public var errorDescription: String? {
        switch self {
        case .openFailed(let s):      return "启动 AU 失败：\(s)"
        case .processNotFound(let s): return "找不到 AU 进程：\(s)"
        }
    }
}

public final class ProcessLauncher {

    /// 用私有 API 通过 SpringBoard 启动 App（侧载 App 可用）。
    public static func open(bundleID: String) -> Bool {
        guard let cls = NSClassFromString("LSApplicationWorkspace"),
              let workspace = cls.perform(NSSelectorFromString("defaultWorkspace"))?.takeUnretainedValue() else {
            return false
        }
        let sel = NSSelectorFromString("openApplicationWithBundleID:")
        let method = class_getInstanceMethod(cls, sel)
        guard let method else { return false }
        typealias Fn = @convention(c) (Any?, Selector, String?) -> Bool
        let imp = method_getImplementation(method)
        let fn = unsafeBitCast(imp, to: Fn.self)
        return fn(workspace, sel, bundleID)
    }

    /// 通过 sysctl 列出所有进程，按可执行名匹配 PID。
    /// AU 的 mach 进程名（p_comm）默认取 "Among Us"，可在设置里覆盖。
    public static func findPID(executableContains needle: String) -> Int32? {
        let candidates = needle.isEmpty ? ["Among", "spacemafia", "among"] : [needle]
        let infos = allProcesses()
        for proc in infos {
            let name = proc.name
            for c in candidates where name.localizedCaseInsensitiveContains(c) {
                return proc.pid
            }
        }
        return nil
    }

    public static func waitForPID(executableContains needle: String,
                                  timeout: TimeInterval = 8,
                                  log: ((String) -> Void)? = nil) async -> Int32? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let pid = findPID(executableContains: needle) { return pid }
            log?("等待 AU 进程出现…")
            try? await Task.sleep(nanoseconds: 400_000_000)
        }
        return nil
    }

    // MARK: - sysctl(KERN_PROC, KERN_PROC_ALL)

    private struct ProcInfo { let pid: Int32; let name: String }

    private static func allProcesses() -> [ProcInfo] {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        var size: size_t = 0
        let rc = mib.withUnsafeMutableBufferPointer { buf in
            sysctl(buf.baseAddress, 3, nil, &size, nil, 0)
        }
        guard rc == 0, size > 0 else { return [] }

        let count = size / MemoryLayout<kinfo_proc>.stride
        var procs = [kinfo_proc](repeating: kinfo_proc(), count: count)
        let got = procs.withUnsafeMutableBytes { raw -> size_t in
            mib.withUnsafeMutableBufferPointer { buf in
                sysctl(buf.baseAddress, 3, raw.baseAddress, &size, nil, 0)
            }
        }
        guard got == 0 else { return [] }

        return procs.compactMap { info in
            let pid = info.kp_proc.p_pid
            guard pid > 0 else { return nil }
            let name = withUnsafePointer(to: info.kp_proc.p_comm) { ptr in
                String(cString: UnsafeRawPointer(ptr).assumingMemoryBound(to: CChar.self))
            }
            return ProcInfo(pid: pid, name: name)
        }
    }
}
