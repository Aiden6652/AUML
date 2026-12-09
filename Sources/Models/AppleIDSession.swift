//  AUML/Sources/Models/AppleIDSession.swift
//  全局唯一的 Apple ID 会话：签名和「选版本下载」共用同一个登录态。
//  - 密码只在登录瞬间经过内存，绝不落盘；会话 token 由后端 core 保管。
//  - 2FA 用 continuation 把挑战交给 UI，用户提交后唤醒登录流程。
//  - 后端通过 AppleBackendProtocol 注入；默认实现明确报「core 未接入」，
//    引入 ipadn AppleAuth / apple-private-apis 后替换 backend 即可全链路生效。

import Foundation

// MARK: - 后端协议（重型 core 的干净接入点）

public protocol AppleBackendProtocol: Sendable {
    /// 发起登录。2FA 挑战通过 onChallenge 回调给 UI，返回后由 submit2FA 补码。
    func signIn(email: String,
                password: String,
                onChallenge: @Sendable @escaping (TwoFactorChallenge) async -> String) async throws -> AppleSession

    /// 列出该 Apple ID 已购/可下载的 AU 版本（数据来自 App Store 购买记录）。
    func listVersions(session: AppleSession) async throws -> [AUVersion]

    /// 下载指定版本，返回加密的本地 IPA URL（后续走 FairPlayCore 解密）。
    func download(version: AUVersion,
                  session: AppleSession,
                  progress: @Sendable @escaping (String) -> Void) async throws -> URL
}

public struct AppleSession: Sendable {
    public let email: String
    /// 不透明会话句柄（TFContext / store cookies 等），由后端 core 解释。
    public let opaque: Data
    public init(email: String, opaque: Data = Data()) {
        self.email = email
        self.opaque = opaque
    }
}

public enum TwoFactorChallenge: Sendable, Equatable {
    case code                       // 标准 6 位验证码
    case sms(phoneHint: String?)    // 短信下发，可能要多号选择
}

/// 默认后端：core 未接入时明确失败，绝不伪造下载/签名结果。
public struct StubAppleBackend: AppleBackendProtocol {
    public init() {}
    public func signIn(email: String, password: String,
                       onChallenge: @Sendable @escaping (TwoFactorChallenge) async -> String) async throws -> AppleSession {
        throw BackendError.coreNotIntegrated("Apple ID 登录 (ipadn AppleAuth)")
    }
    public func listVersions(session: AppleSession) async throws -> [AUVersion] { [] }
    public func download(version: AUVersion, session: AppleSession,
                         progress: @Sendable @escaping (String) -> Void) async throws -> URL {
        throw BackendError.coreNotIntegrated(
            "App Store IPA 下载：需 ipadn SAP 签名 core（Go WASM+Unicorn，v2.3.6+ 闭源）。请先用 ipadn 下载并解密该版本 IPA，再在 AUML 里「导入 IPA」继续"
        )
    }
}

// MARK: - 会话状态机

@MainActor
public final class AppleIDSession: ObservableObject {

    public static let shared = AppleIDSession()

    public enum Stage: Equatable {
        case signedOut
        case signingIn
        case awaiting2FA(TwoFactorChallenge)
        case signedIn(String)
        case failed(String)

        public var isBusy: Bool {
            switch self { case .signingIn: return true; default: return false }
        }
    }

    @Published public var stage: Stage = .signedOut
    @Published public var email: String = ""
    @Published public var versions: [AUVersion] = []
    @Published public var selectedVersion: AUVersion?
    @Published public var log: [String] = []

    /// 当前会话（登录成功后由后端返回）。签名与下载共用它。
    public private(set) var session: AppleSession?

    /// 版本列表/下载走 App Store store 后端（独立 store 登录）。
    public var backend: any AppleBackendProtocol = StoreAppleBackend()

    private var codeContinuation: CheckedContinuation<Result<String, Error>, Never>?
    private var challenge: TwoFactorChallenge = .code

    private init() {}

    public func appendLog(_ s: String) {
        log.append(s)
        if log.count > 200 { log.removeFirst(log.count - 200) }
    }

    // MARK: 登录

    public func signIn(email: String, password: String) async {
        guard !stage.isBusy else { return }
        self.email = email
        stage = .signingIn
        appendLog("Apple ID：正在登录 \(email)…")

        // SideSign 真实登录（anisette + SRP + 2FA）。
        // verificationHandler 在 @Sendable 上下文里请求验证码：切回 MainActor 挂起，
        // 等 UI 调 submit2FA 唤醒 codeContinuation。
        let codeProvider: @Sendable () async throws -> String = { [weak self] in
            guard let self else { return "" }
            let code: Result<String, Error> = await withCheckedContinuation { (cont: CheckedContinuation<Result<String, Error>, Never>) in
                Task { @MainActor in
                    self.stage = .awaiting2FA(.code)
                    self.codeContinuation = cont
                }
            }
            switch code {
            case .success(let c): return c
            case .failure(let e): throw e
            }
        }
        let onChallenge: @Sendable (Side2FAChallenge) -> Void = { [weak self] ch in
            Task { @MainActor in
                guard let self else { return }
                switch ch {
                case .trustedDevice:
                    self.stage = .awaiting2FA(.code)
                    self.appendLog("Apple ID：请在受信任设备上确认，或输入验证码")
                case .sms(let phones):
                    let hint = phones.first?.number
                    self.stage = .awaiting2FA(.sms(phoneHint: hint))
                    self.appendLog("Apple ID：短信验证码已发往 \(hint ?? "受信任号码")")
                case .voice(let phones):
                    let hint = phones.first?.number
                    self.stage = .awaiting2FA(.sms(phoneHint: hint))
                case .selectMethod(let preferred):
                    self.appendLog("Apple ID：2FA 方式 \(preferred)")
                }
            }
        }

        do {
            try await SideSignBackend.shared.signIn(
                email: email, password: password,
                onChallenge: onChallenge, codeProvider: codeProvider
            )
            // 登录态存进 AppleSession.opaque（编码 Session），供签名/下载共用。
            let sess = SideSignBackend.shared.session
            let opaque = try? JSONEncoder().encode(sess)
            self.session = AppleSession(email: email, opaque: opaque ?? Data())
            stage = .signedIn(email)
            appendLog("Apple ID：登录成功（SideSign）")
        } catch {
            stage = .failed(error.localizedDescription)
            appendLog("✗ \(error.localizedDescription)")
        }
    }

    /// UI 在 2FA 页提交验证码
    public func submit2FA(_ code: String) {
        guard case .awaiting2FA = stage else { return }
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let cont = codeContinuation
        codeContinuation = nil
        stage = .signingIn
        cont?.resume(returning: .success(trimmed))
    }

    public func cancel2FA() {
        let cont = codeContinuation
        codeContinuation = nil
        cont?.resume(returning: .failure(BackendError.cancelled))
        stage = .signedOut
    }

    public func signOut() {
        session = nil
        versions = []
        selectedVersion = nil
        stage = .signedOut
    }

    // MARK: 版本列表

    public func loadVersions() async {
        guard let session else {
            stage = .failed(BackendError.needsLogin.localizedDescription)
            return
        }
        appendLog("正在获取可下载的版本…")
        do {
            let list = try await backend.listVersions(session: session)
            self.versions = list
            if self.selectedVersion == nil { self.selectedVersion = list.first }
            appendLog("找到 \(list.count) 个版本")
        } catch {
            appendLog("✗ 版本列表：\(error.localizedDescription)")
        }
    }

    /// 让签名流程也能拿到同一个会话句柄
    public var currentSession: AppleSession? { session }
}
