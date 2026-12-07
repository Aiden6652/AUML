//  NebulaLauncher/Sources/JIT/JITEnabler.swift
//  StikJIT 封装：给 AU 进程开 JIT + 注入 Nebula 合并脚本。
//
//  API 全部来自 StikJIT 源码实证（Sources/StikJIT.swift, ScriptRunner.swift），
//  非猜测。StikJIT MPL-2.0，本文件 AGPL-3.0 —— 静态链接符合 MPL-2.0 文件级 copyleft。
//
//  重要：StikJIT 的 prepareDevice/enableJIT 是同步阻塞的，必须在 helper extension
//  的独立串行队列上跑，不能 async/并发拆分。自 attach 会死锁，所以 host 参与
//  breakpoint 协议，helper 跑框架本体，XPC 通信。

import Foundation
import StikJIT

/// JIT 启用结果，回传给 UI。
public enum JITEnableResult {
    case success(stages: [String])
    case failure(String)
}

/// 在 helper extension 进程里调用。host 把 PID / pairing / 脚本 通过 XPC 传进来。
public final class JITEnabler {

    /// 配对文件约定路径（host app Documents，导入时不打印内容）。
    public static func pairingFileURL(in documents: URL) -> URL {
        let dir = documents.appendingPathComponent("StikJIT", isDirectory: true)
        return dir.appendingPathComponent("pairingFile.plist")
    }

    /// DDI 缓存目录（helper 自己的 Library/StikJIT）。
    /// 用 StikJIT 官方 `.default(in:)` 工厂，5 个路径全部由框架按系统版本自选，别自己拼。
    public static func ddiPaths(in library: URL) -> StikJIT.DDIPaths {
        let dir = library.appendingPathComponent("StikJIT", isDirectory: true)
        return .default(in: dir)
    }

    /// 加载合并脚本 (universal JIT 协议 + Nebula brk#0x70 代写 + SIGSEGV 投递)
    /// 并 base64 编码成 customBase64 注入。脚本是开发者固定资源，不是用户设置。
    public static func loadNebulaScript() throws -> StikJIT.Script {
        guard let url = Bundle.main.url(forResource: "nebula-universal", withExtension: "js") else {
            throw JITError.scriptMissing
        }
        let source = try String(contentsOf: url, encoding: .utf8)
        guard !source.isEmpty else { throw JITError.scriptEmpty }
        return .customBase64(Data(source.utf8).base64EncodedString())
    }

    /// 主入口：在 helper 的串行队列上同步调用。
    ///
    /// - Parameters:
    ///   - targetPID: 目标 AU 进程 PID（host getpid() 通过 XPC 传来；若 App 自己就是宿主则 getpid()）
    ///   - pairingFile: 已导入的配对文件 URL
    ///   - libraryDir: helper 的 Library 目录（放 DDI 缓存）
    ///   - onStage: 准备阶段进度回调
    ///   - onLog: 脚本运行日志（来自 log()）
    public static func enable(
        targetPID: Int32,
        pairingFile: URL,
        libraryDir: URL,
        onStage: @escaping (String) -> Void,
        onLog: @escaping (String) -> Void
    ) -> JITEnableResult {
        guard #available(iOS 17.4, *) else {
            return .failure("StikJIT 需要 iOS 17.4+")
        }
        guard FileManager.default.fileExists(atPath: pairingFile.path) else {
            return .failure("配对文件不存在，请先导入")
        }

        let script: StikJIT.Script
        do {
            script = try loadNebulaScript()
        } catch {
            return .failure("合并脚本加载失败: \(error)")
        }

        let ddi = ddiPaths(in: libraryDir)

        do {
            // 新版 API：enableJIT 内部会先 prepareDevice（下/挂 DDI），
            // 再 attach + 跑脚本。一个调用完成全部。
            try StikJIT.enableJIT(
                targetPID: targetPID,
                pairingFile: pairingFile,
                ddiPaths: ddi,
                configuration: .default,
                script: script,
                forceScript: false,
                preparationProgress: { stage in
                    onStage(Self.describe(stage))
                },
                progress: { message in
                    onLog(message)
                }
            )
            return .success(stages: ["DDI 就绪", "debugger attach", "Nebula 脚本完成(代写+JIT页bless+SIGSEGV转发)", "detach"])
        } catch {
            return .failure("enableJIT 失败: \(error)")
        }
    }

    /// 仅查询 TXM 状态（host 也可用； informational）。
    public static var txmStatus: String {
        guard let present = StikJIT.isTXMPresent else { return "Unknown" }
        return present ? "Present" : "Not Present"
    }

    private static func describe(_ stage: StikJIT.PreparationStage) -> String {
        switch stage {
        case .checkingReachability: return "检查设备连通"
        case .checkingDDI:          return "检查 DDI"
        case .downloadingDDI(let f, let s): return "下载 DDI \(Int(f*100))% \(s)"
        case .mountingDDI(let f):   return "挂载 DDI \(Int(f*100))%"
        case .verifyingDDI:         return "校验 DDI"
        case .ready:                return "就绪"
        }
    }
}

public enum JITError: LocalizedError {
    case scriptMissing
    case scriptEmpty
    public var errorDescription: String? {
        switch self {
        case .scriptMissing: return "nebula-universal.js 未打入 bundle"
        case .scriptEmpty:   return "nebula-universal.js 为空"
        }
    }
}
