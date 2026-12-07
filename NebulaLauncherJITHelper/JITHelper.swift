//  NebulaLauncherJITHelper/JITHelper.swift
//  App Extension 入口：在独立进程里跑 StikJIT（自 attach 会死锁，所以必须独立进程）。
//
//  ⚠️ App Extension 不能作为 XPC service listener（沙箱限制）。
//  两种正确做法：
//   A. 用 Mach service + launchd plist（需 SMJobBless，侧载不适用）
//   B. 用另一个"helper App"（独立 bundle id，URL scheme / 分布式通知通信）
//  当前选 B：helper 是一个独立小 App，用 DistributedNotification 接收 host 请求。
//  见 docs/ARCHITECTURE.md 的进程模型。

import Foundation
import StikJIT

// 注：实际落地时把下面的 NSXPCListener 换成 DistributedNotificationCenter 监听，
// 或把 helper 做成独立 App 并用 Darwin notification + App Group 共享配对文件。
// 这里保留 XPC 语义骨架，接口清晰。

final class JITHelperDelegate: NSObject, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection new: NSXPCConnection) -> Bool {
        new.exportedInterface = NSXPCInterface(with: JITHelperProtocol.self)
        new.exportedObject = JITHelperService()
        new.resume()
        return true
    }
}

final class JITHelperService: NSObject, JITHelperProtocol {
    /// 必须在专用串行队列上同步跑，不能 Task/并发。
    private let queue = DispatchQueue(label: "com.nebula.jit.helper.serial")

    func enableJIT(
        targetPID: Int32,
        pairingFile: Data,
        scriptBase64: String,
        reply: @escaping (Result<[String], String>) -> Void
    ) {
        queue.async {
            // 1. 配对文件写临时路径，用完立即删
            let tmp = FileManager.default.temporaryDirectory
                .appendingPathComponent("pairing-\(UUID().uuidString).plist")
            do {
                try pairingFile.write(to: tmp)
                defer { try? FileManager.default.removeItem(at: tmp) }

                // 2. DDI 缓存目录（helper 的 Library）
                //    用 StikJIT 官方工厂，不引用主 target 的 JITEnabler（helper 编译单元里没有它）
                let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
                let ddiDir = library.appendingPathComponent("StikJIT", isDirectory: true)
                let ddi = StikJIT.DDIPaths.default(in: ddiDir)

                // 3. 同步 enableJIT
                var logs: [String] = []
                try StikJIT.enableJIT(
                    targetPID: targetPID,
                    pairingFile: tmp,
                    ddiPaths: ddi,
                    configuration: .default,
                    script: .customBase64(scriptBase64),
                    forceScript: false,
                    preparationProgress: { stage in
                        logs.append("\(stage)")
                    },
                    progress: { msg in logs.append(msg) }
                )
                reply(.success(logs))
            } catch {
                reply(.failure(error.localizedDescription))
            }
        }
    }
}
