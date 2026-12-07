//  NebulaLauncher/Sources/JIT/JITMethodRouter.swift
//  三种 JIT 方法统一路由（来自 StikJIT INTEGRATION.md 官方设计）：
//   1. .builtInStikJIT — iOS 17.4+，App 内 helper extension 跑 StikJIT（无电脑、无需 StikDebug App）
//   2. .stikDebug      — 跳 stikdebug:// URL，把 Nebula 脚本用 script-data 传过去（低版本/无 helper 兜底）
//   3. .waitForDebugger— 兼容兜底，等外部调试器 attach
//
//  关键：所有方法都走同一个 host 协调器；先查 get-task-allow，JIT 已就绪就直接返回，
//  TXM 机型必须等 script breakpoint 协议跑完才算就绪；失败不静默 falls through。

import Foundation
import UIKit
import StikJIT

public enum JITMethod: String, CaseIterable, Identifiable {
    case builtInStikJIT = "内置 StikJIT"
    case stikDebug = "StikDebug 跳转"
    case waitForDebugger = "等待调试器"

    public var id: String { rawValue }
}

public enum JITRouteResult {
    case launched                    // 方法已发起，等 App 回到前台后走 readiness 检查
    case alreadyReady
    case failure(String)
}

public final class JITMethodRouter {

    public static let shared = JITMethodRouter()
    private init() {}

    /// 统一入口。targetPID 一般就是本 App 自己（AU 由启动器 launch 后，脚本 attach 的是 AU 的 PID；
    /// 若采用 host-as-target 模式则 getpid()）。caller 传实际值。
    public func route(
        method: JITMethod,
        targetPID: Int32,
        nebulaScriptURL: URL,
        onLog: @escaping (String) -> Void
    ) -> JITRouteResult {
        // 先查 get-task-allow：侧载 App 必须带这个 entitlement 才能被调试器 attach。
        guard hasGetTaskAllow() else {
            return .failure("App 缺少 get-task-allow entitlement，无法开 JIT。请用自有证书重签。")
        }

        switch method {
        case .builtInStikJIT:
            return routeBuiltIn(targetPID: targetPID, onLog: onLog)

        case .stikDebug:
            return routeStikDebug(targetPID: targetPID, nebulaScriptURL: nebulaScriptURL, onLog: onLog)

        case .waitForDebugger:
            onLog("等待外部调试器 attach…（TXM 机型需脚本跑完 breakpoint 协议）")
            return .launched
        }
    }

    // MARK: - 内置 StikJIT（推荐，iOS 17.4+）

    private func routeBuiltIn(targetPID: Int32, onLog: @escaping (String) -> Void) -> JITRouteResult {
        guard #available(iOS 17.4, *) else {
            return .failure("内置 StikJIT 需要 iOS 17.4+；低版本请用 StikDebug 跳转")
        }
        // XPC 唤起 helper extension，在 helper 串行队列上同步跑 StikJIT.enableJIT。
        // 见 Sources/JIT/JITEnabler.swift + NebulaLauncherJITHelper/。
        JITXPCClient.shared.enable(targetPID: targetPID) { result in
            switch result {
            case .success: onLog("内置 StikJIT 完成")
            case .failure(let e): onLog("内置 StikJIT 失败: \(e.localizedDescription)")
            }
        }
        return .launched
    }

    // MARK: - StikDebug 跳转（低版本 / 无 helper 兜底）

    private func routeStikDebug(
        targetPID: Int32,
        nebulaScriptURL: URL,
        onLog: @escaping (String) -> Void
    ) -> JITRouteResult {
        guard let bundleID = Bundle.main.bundleIdentifier else {
            return .failure("取不到 bundle ID")
        }

        var components = URLComponents()
        components.scheme = "stikdebug"
        components.host = "enable-jit"
        components.queryItems = [
            URLQueryItem(name: "bundle-id", value: bundleID),
            URLQueryItem(name: "pid", value: String(targetPID)),
        ]

        // StikJIT 官方：TXM/SPTM 机型必须传脚本；非 TXM 只 attach 即可，不传。
        // Unknown 当作 Present 处理（宁可多传脚本，不能漏）。
        let txmPresent = StikJIT.isTXMPresent ?? true
        if txmPresent {
            do {
                let scriptData = try Data(contentsOf: nebulaScriptURL)
                components.queryItems?.append(
                    URLQueryItem(name: "script-data", value: scriptData.base64EncodedString())
                )
                onLog("TXM 机型： Nebula 脚本已随 script-data 传递（用户无需在 StikDebug 装脚本）")
            } catch {
                return .failure("读取 Nebula 脚本失败: \(error.localizedDescription)")
            }
        }

        guard let url = components.url else {
            return .failure("构造 stikdebug:// URL 失败")
        }
        guard UIApplication.shared.canOpenURL(url) else {
            return .failure("未安装 StikDebug。请侧载 StikDebug，或改用内置 StikJIT")
        }
        UIApplication.shared.open(url) { ok in
            onLog(ok ? "已跳转 StikDebug" : "iOS 拒绝打开 StikDebug")
        }
        return .launched
    }

    // MARK: - get-task-allow 检测（Security framework SPI，非 App Store-safe）

    private func hasGetTaskAllow() -> Bool {
        // 实测方法：csops(CS_OPS_STATUS) 看 CS_GET_TASK_ALLOW 位，或直接尝试 task_for_pid(getpid())。
        // 侧载 App（自有证书）必有此位；企业证书/App Store 正版没有。
        #if targetEnvironment(simulator)
        return true
        #else
        var flags: UInt32 = 0
        let r = withUnsafeMutablePointer(to: &flags) { ptr in
            csops(Int32(getpid()), CS_OPS_STATUS, ptr, UInt32(MemoryLayout<UInt32>.size))
        }
        return r == 0 && (flags & UInt32(CS_GET_TASK_ALLOW)) != 0
        #endif
    }
}

// csops / CS_OPS_STATUS / CS_GET_TASK_ALLOW 的 Swift 桥接
#if canImport(Darwin)
import Darwin
private let CS_OPS_STATUS: Int32 = 0
private let CS_GET_TASK_ALLOW: UInt32 = 0x4
@_silgen_name("csops")
private func csops(_ pid: Int32, _ ops: Int32, _ flags: UnsafeMutablePointer<UInt32>, _ flagsSize: UInt32) -> Int32
#endif

/// XPC 客户端占位：helper extension 跑 StikJIT 本体，host 参与 breakpoint 协议。
/// 实际 XPC protocol 在 NebulaLauncherJITHelper/JITXPCProtocol.swift 定义。
enum JITXPError: LocalizedError {
    case notImplemented(String)
    var errorDescription: String? {
        switch self { case .notImplemented(let s): return s }
    }
}

final class JITXPCClient {
    static let shared = JITXPCClient()
    private init() {}

    func enable(targetPID: Int32, completion: @escaping (Result<Void, JITXPError>) -> Void) {
        // TODO: 连接 helper extension 的 XPC listener，传 pid + pairing + script，收 result。
        // 见 docs/ARCHITECTURE.md 的 XPC 契约。
        completion(.failure(.notImplemented("helper XPC 未实现（见 docs/ARCHITECTURE.md）")))
    }
}
