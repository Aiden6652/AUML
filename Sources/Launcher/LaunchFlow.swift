//  NebulaLauncher/Sources/Launcher/LaunchFlow.swift
//  一键流程编排：下载 → 解密 → 签名安装 → 开 JIT → 启动 AU。
//  这里只做状态机骨架；各步骤实现在 Signing/IPA/JIT 模块。

import Foundation
import SwiftUI

@MainActor
final class LaunchFlow: ObservableObject {
    @Published var stage: FlowStage = .idle
    @Published var log: [String] = []
    @Published var signingMethod: SigningMethod = .appleID
    @Published var jitMethod: JITMethod = .builtInStikJIT
    /// 用户导入的 loader dylib（NOS 的 libnebula_standard.dylib）。不随 App 分发，用户自行导入。
    @Published var loaderDylibURL: URL?

    enum FlowStage: Equatable {
        case idle
        case downloading, decrypting, injecting, signing, installing
        case enablingJIT
        case readyToLaunch
        case launching
        case failed(String)

        var isBusy: Bool {
            switch self {
            case .downloading, .decrypting, .injecting, .signing, .installing, .enablingJIT, .launching: return true
            default: return false
            }
        }
    }

    enum SigningMethod: String, CaseIterable, Identifiable {
        case appleID = "Apple ID"
        case certificate = "证书"
        var id: String { rawValue }
        var labelKey: String {
            switch self {
            case .appleID: return "sign.method.appleID"
            case .certificate: return "sign.method.certificate"
            }
        }
    }

    func appendLog(_ s: String) {
        log.append(s)
        if log.count > 400 { log.removeFirst(log.count - 400) }
    }

    func clearLog() { log.removeAll() }

    /// 完整一键流程（骨架，逐步接真实实现）
    func runFullFlow() async {
        guard !stage.isBusy else { return }
        do {
            // 1. 下载 AU IPA
            stage = .downloading
            appendLog(L("install.downloading"))
            let encryptedIPA = try await IPAProvider.shared.downloadAmongUs { s in self.appendLog(s) }

            // 2. 未越狱解密（FairPlayCore）
            stage = .decrypting
            self.appendLog(L("install.decrypting"))
            let decryptedIPA = try await IPAProvider.shared.decrypt(encryptedIPA) { s in self.appendLog(s) }

            // 3. 注入 loader dylib（不算改 IPA，用户确认）
            stage = .injecting
            self.appendLog(L("install.injecting"))
            guard let loader = loaderDylibURL else {
                throw SigningError.fileMissing("loader dylib 未导入")
            }
            let injectedIPA = try await IPAProvider.shared.injectLoader(
                ipa: decryptedIPA,
                loaderDylib: loader,
                progress: { s in self.appendLog(s) }
            )

            // 4. 签名 + 安装
            stage = .signing
            let credential: SigningCredential
            switch signingMethod {
            case .appleID: credential = .appleID
            case .certificate:
                // 真实实现里从文件选择器拿 p12/provision；这里用占位错误提示
                appendLog(L("sign.cert.importP12"))
                throw SigningError.invalidCredential("未选择证书文件")
            }
            let signedIPA = try await AppSigner.sign(
                ipa: injectedIPA,
                credential: credential,
                bundleID: "com.innersloth.spacemafia",
                progress: { s in self.appendLog(L(s.localizationKey)) }
            )
            stage = .installing
            try await InstallService.install(signedIPA) { s in self.appendLog(s) }

            // 4. 开 JIT（StikJIT 内置 / StikDebug 跳转 / 等调试器）
            stage = .enablingJIT
            appendLog(L("jit.enabling"))
            // 见 JITMethodRouter；targetPID 视启动模式而定

            // 5. 就绪，等用户点启动
            stage = .readyToLaunch
            appendLog(L("install.done"))
        } catch {
            stage = .failed(error.localizedDescription)
            appendLog("✗ \(error.localizedDescription)")
        }
    }
}
