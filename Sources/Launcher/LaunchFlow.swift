//  AUML/Sources/Launcher/LaunchFlow.swift
//  一键流程编排：用户上传（或选版本下载）IPA → 解密 → 注入 loader（服务器拉取或上传）
//  → 不签名直接安装 → JIT → 启动 AU。
//  后端 core（App Store 下载 / 原生安装）通过协议注入，默认实现明确报「未接入」。

import Foundation
import SwiftUI

@MainActor
final class LaunchFlow: ObservableObject {

    static let auBundleID = "com.innersloth.spacemafia"

    // MARK: 用户选择 / 导入
    @Published var stage: FlowStage = .idle
    @Published var log: [String] = []
    @Published var signingMethod: SigningMethod = .appleID
    @Published var jitMethod: JITMethod = .builtInStikJIT
    @Published var source: IPASource = .local    // 不签名直装：默认用户上传 IPA

    @Published var loaderSource: LoaderSource = .local   // 加载器来源：服务器拉取 / 本地上传
    @Published var loaderDylibURL: URL?        // NOS loader dylib，用户导入或从服务器拉取
    @Published var importedIPAURL: URL?        // 「导入 IPA」模式
    @Published var selectedVersion: AUVersion? // 「选版本下载」模式
    @Published var pairingFileURL: URL?        // StikDebug 内置：配对文件
    @Published var p12URL: URL?                // 证书签名
    @Published var provisionURL: URL?
    @Published var certPassword: String = ""
    @Published var auExecutableName: String = "Among Us" // sysctl 查 PID 用

    // sheet 开关
    @Published var showLogin = false
    @Published var showVersionPicker = false
    @Published var showCertImport = false
    @Published var showPairingImport = false
    @Published var showLoaderImport = false
    @Published var showIPAImport = false

    enum FlowStage: Equatable {
        case idle
        case downloading, decrypting, injecting, signing, installing
        case launchingAU, enablingJIT
        case readyToLaunch
        case launching
        case failed(String)

        var isBusy: Bool {
            switch self {
            case .downloading, .decrypting, .injecting, .signing, .installing,
                 .launchingAU, .enablingJIT, .launching: return true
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

    enum IPASource: String, CaseIterable, Identifiable {
        case download = "下载"
        case local = "导入 IPA"
        var id: String { rawValue }
        var labelKey: String {
            switch self {
            case .download: return "source.download"
            case .local: return "install.importIPA"
            }
        }
    }

    enum LoaderSource: String, CaseIterable, Identifiable {
        case server = "服务器拉取"
        case local = "本地上传"
        var id: String { rawValue }
        var labelKey: String {
            switch self {
            case .server: return "loader.source.server"
            case .local: return "loader.source.local"
            }
        }
    }

    func appendLog(_ s: String) {
        log.append(s)
        if log.count > 400 { log.removeFirst(log.count - 400) }
    }

    func clearLog() { log.removeAll() }

    /// 入口：先确保前置条件齐了，再跑整条链。
    func runFullFlow() async {
        guard !stage.isBusy else { return }

        // 前置校验（在起任何异步之前，给用户明确提示）
        switch loaderSource {
        case .server:
            guard ResourceServer.isConfigured else {
                stage = .failed(L("server.notConfigured"))
                appendLog("✗ \(L("server.notConfigured"))")
                return
            }
        case .local:
            guard loaderDylibURL != nil else {
                stage = .failed(L("install.importDylib"))
                appendLog("✗ \(L("install.importDylib"))")
                return
            }
        }
        guard pairingFileURL != nil else {
            stage = .failed(L("jit.pairing.missing"))
            appendLog("✗ \(L("jit.pairing.missing"))")
            return
        }
        if case .download = source {
            guard AppleIDSession.shared.currentSession != nil else {
                showLogin = true
                stage = .failed(L("error.needsLogin"))
                appendLog("✗ \(L("error.needsLogin"))")
                return
            }
            guard selectedVersion != nil else {
                showVersionPicker = true
                stage = .failed(L("version.pick"))
                appendLog("✗ \(L("version.pick"))")
                return
            }
        }
        if case .local = source {
            guard importedIPAURL != nil else {
                stage = .failed(L("install.importIPA"))
                appendLog("✗ \(L("install.importIPA"))")
                return
            }
        }
        // 不再签名 IPA：p12 / 证书相关前置校验已移除

        do {
            // 1. 拿加密 IPA
            stage = .downloading
            let encryptedIPA: URL
            switch source {
            case .download:
                appendLog(L("install.downloading"))
                guard let v = selectedVersion, let sess = AppleIDSession.shared.currentSession else {
                    throw BackendError.needsLogin
                }
                encryptedIPA = try await AppleIDSession.shared.backend.download(version: v, session: sess) { [weak self] s in
                    Task { @MainActor in self?.appendLog(s) }
                }
            case .local:
                appendLog(L("source.local"))
                encryptedIPA = importedIPAURL!
            }

            // 2. 未越狱解密（FairPlayCore，纯 C 已编进 App）
            stage = .decrypting
            appendLog(L("install.decrypting"))
            let decryptedIPA = try await IPAProvider.shared.decrypt(encryptedIPA) { [weak self] s in
                Task { @MainActor in self?.appendLog(s) }
            }

            // 3. 拿 loader dylib：服务器拉取（地址在设置页配置）或本地上传
            let resolvedLoader: URL
            switch loaderSource {
            case .server:
                resolvedLoader = try await ResourceServer.fetch(
                    .loader, file: ResourceServer.loaderFileName,
                    progress: { [weak self] s in Task { @MainActor in self?.appendLog(s) } }
                )
                loaderDylibURL = resolvedLoader
            case .local:
                resolvedLoader = loaderDylibURL!
            }

            // 4. 注入 loader dylib（LC_LOAD_DYLIB，用户确认不算改 IPA）
            stage = .injecting
            appendLog(L("install.injecting"))
            let injectedIPA = try await IPAProvider.shared.injectLoader(
                ipa: decryptedIPA,
                loaderDylib: resolvedLoader,
                progress: { [weak self] s in Task { @MainActor in self?.appendLog(s) } }
            )

            // 5. 不再签名 IPA：注入后直接安装（保留原 bundle id → 保住 PC 联机）
            stage = .installing
            appendLog(L("install.nosign"))
            try await InstallService.install(injectedIPA) { [weak self] s in
                Task { @MainActor in self?.appendLog(s) }
            }

            // 6. 启动 AU 并拿 PID
            stage = .launchingAU
            appendLog(L("jit.launchingAU"))
            guard ProcessLauncher.open(bundleID: Self.auBundleID) else {
                throw LauncherError.openFailed(Self.auBundleID)
            }
            guard let pid = await ProcessLauncher.waitForPID(
                executableContains: auExecutableName,
                log: { s in Task { @MainActor in self.appendLog(s) } }
            ) else {
                throw LauncherError.processNotFound(auExecutableName)
            }
            appendLog("AU PID = \(pid)")

            // 7. 开 JIT（内置 StikJIT / 等调试器）
            stage = .enablingJIT
            appendLog(L("jit.enabling"))
            guard let scriptURL = Bundle.main.url(forResource: "nebula-universal", withExtension: "js") else {
                throw JITError.scriptMissing
            }
            let jitOK = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
                let r = JITMethodRouter.shared.route(
                    method: jitMethod,
                    targetPID: pid,
                    pairingFile: pairingFileURL!,
                    nebulaScriptURL: scriptURL,
                    onLog: { s in Task { @MainActor in self.appendLog(s) } },
                    onFinish: { result in
                        switch result {
                        case .success(let stages):
                            Task { @MainActor in stages.forEach { self.appendLog("✓ \($0)") } }
                            cont.resume(returning: true)
                        case .failure(let msg):
                            Task { @MainActor in self.appendLog("✗ \(msg)") }
                            cont.resume(returning: false)
                        }
                    }
                )
                if case .failure(let msg) = r {
                    Task { @MainActor in self.appendLog("✗ \(msg)") }
                    cont.resume(returning: false)
                } else if case .waitForDebugger = jitMethod {
                    // 等待调试器是「发起即返回」，不阻塞流程
                    cont.resume(returning: true)
                }
            }
            guard jitOK else { throw JITRouteError.failed }

            stage = .readyToLaunch
            appendLog(L("install.done"))
        } catch {
            stage = .failed(error.localizedDescription)
            appendLog("✗ \(error.localizedDescription)")
        }
    }
}

public enum JITRouteError: LocalizedError {
    case failed
    public var errorDescription: String? { "JIT 开启失败" }
}
