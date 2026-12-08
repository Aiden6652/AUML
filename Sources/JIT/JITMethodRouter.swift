//  AUML/Sources/JIT/JITMethodRouter.swift
//  JIT 路由：StikDebug 的「功能」内置到 AUML —— 用户只在 UI 里导入一个配对文件，
//  AUML 直接用 StikJIT attach 到 AU 进程、注入合并脚本。不跳外部 App、不搬它的 UI。
//
//  StikJIT 的 enableJIT 是同步阻塞的：必须在后台串行队列跑，跑完回主线程汇报。
//  attach 目标是 AU（另一个进程），不是 AUML 自己，所以无「自 attach 死锁」，
//  不需要 helper extension / XPC。

import Foundation

public enum JITMethod: String, CaseIterable, Identifiable {
    case builtInStikJIT = "内置 StikJIT"
    case waitForDebugger = "等待调试器"

    public var id: String { rawValue }
}

public enum JITRouteResult {
    case launched
    case alreadyReady
    case failure(String)
}

public final class JITMethodRouter {

    public static let shared = JITMethodRouter()
    private init() {}

    /// 统一入口。
    /// - targetPID: AU 进程 PID（先 launchAU 再 waitForPID 拿到）
    /// - pairingFile: 用户在 UI 导入的配对文件
    /// - scriptURL: nebula-universal.js（开发者固定资源）
    public func route(
        method: JITMethod,
        targetPID: Int32,
        pairingFile: URL,
        nebulaScriptURL: URL,
        onLog: @escaping @Sendable (String) -> Void,
        onFinish: @escaping @Sendable (Result<[String], Error>) -> Void
    ) -> JITRouteResult {
        guard hasGetTaskAllow() else {
            return .failure("App 缺少 get-task-allow entitlement，无法开 JIT。请用自有证书重签。")
        }
        guard FileManager.default.fileExists(atPath: pairingFile.path) else {
            return .failure("请先导入配对文件")
        }

        switch method {
        case .waitForDebugger:
            onLog("等待外部调试器 attach…（TXM 机型需脚本跑完 breakpoint 协议）")
            return .launched

        case .builtInStikJIT:
            guard #available(iOS 17.4, *) else {
                return .failure("内置 StikJIT 需要 iOS 17.4+")
            }
            // 串行后台队列：enableJIT 内部 prepareDevice + attach + 脚本全程同步阻塞。
            JITQueue.serial.async {
                let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
                let result = JITEnabler.enable(
                    targetPID: targetPID,
                    pairingFile: pairingFile,
                    libraryDir: library,
                    onStage: { s in onLog("[准备] \(s)") },
                    onLog: { s in onLog(s) }
                )
                switch result {
                case .success(let stages):
                    onFinish(.success(stages))
                case .failure(let msg):
                    onFinish(.failure(JITRuntimeError(msg)))
                }
            }
            return .launched
        }
    }

    // MARK: - get-task-allow 检测（Security framework SPI，非 App Store-safe）

    private func hasGetTaskAllow() -> Bool {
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

public struct JITRuntimeError: LocalizedError {
    public let msg: String
    public init(_ msg: String) { self.msg = msg }
    public var errorDescription: String? { msg }
}

/// 专用串行队列，保证 StikJIT 不被并发拆分
private enum JITQueue {
    static let serial = DispatchQueue(label: "com.aumod.launcher.jit.serial", qos: .userInitiated)
}

#if canImport(Darwin)
import Darwin
private let CS_OPS_STATUS: Int32 = 0
private let CS_GET_TASK_ALLOW: UInt32 = 0x4
@_silgen_name("csops")
private func csops(_ pid: Int32, _ ops: Int32, _ flags: UnsafeMutablePointer<UInt32>, _ flagsSize: UInt32) -> Int32
#endif
