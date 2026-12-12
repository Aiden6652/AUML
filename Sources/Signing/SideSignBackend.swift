//  AUML/Sources/Signing/SideSignBackend.swift
//  Apple ID 登录 + 免费开发证书签名 —— 基于 SideSign (AGPL-3.0, SideStore 官方)。
//  SideSign 内含 anisette v3 远程 provider + GrandSlam SRP 登录 + 2FA + 证书/描述文件 + 签名。
//  本仓为 GPL-3.0-only，SideSign 以 SPM 依赖外置、仅借鉴接入思路，不并入本仓源码。
//
//  登录链：anisette 服务器拿设备身份 → SRP 登录 → 2FA → AuthSession(session+account)。
//  签名链：AuthSession → Team → addCertificate → addAppID/registerDevice →
//          createProvisioningProfile → AppBundleSigner.signApp。

import Foundation
import SideSign
#if canImport(UIKit)
import UIKit
#endif

// MARK: - anisette 服务器节点（内置 + 自定义）

public enum AnisetteServerStore {
    /// 内置节点。国内直连优先（ani.xu30.top 社区实测免代理），再放官方/社区节点。
    public static let builtin: [String] = [
        "https://ani.xu30.top",
        "https://ani.sidestore.io",
        "https://ani.stikstore.app",
        "https://anisette.crystall1ne.dev",
        "https://ani2.stikstore.app",
    ]

    private static let customKey = "auml.anisette.custom"
    private static let selectedKey = "auml.anisette.selected"

    public static var custom: String? {
        get { UserDefaults.standard.string(forKey: customKey) }
        set { UserDefaults.standard.set(newValue, forKey: customKey) }
    }

    public static var selected: String {
        get { UserDefaults.standard.string(forKey: selectedKey) ?? builtin.first! }
        set { UserDefaults.standard.set(newValue, forKey: selectedKey) }
    }

    public static var activeAddress: String {
        if let custom, !custom.isEmpty { return custom }
        return selected
    }

    public static var allServers: [String] {
        var list = builtin
        if let custom, !custom.isEmpty, !list.contains(custom) { list.insert(custom, at: 0) }
        return list
    }

    public static func url() throws -> URL {
        let addr = activeAddress
        guard let url = URL(string: addr),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            throw SideSignError.badAnisetteServer(addr)
        }
        return url
    }
}

public enum SideSignError: LocalizedError {
    case badAnisetteServer(String)
    case noTeam
    case notLoggedIn
    case signFailed(String)

    public var errorDescription: String? {
        switch self {
        case .badAnisetteServer(let s): return "anisette 服务器地址无效: \(s)"
        case .noTeam: return "账号下没有可用的开发团队"
        case .notLoggedIn: return "请先登录 Apple ID"
        case .signFailed(let s): return "签名失败: \(s)"
        }
    }
}

// MARK: - SideSign 后端

/// 封装 SideSign 的 Apple ID 登录与签名。全局单例，登录态内存持有（不落盘凭据）。
@MainActor
public final class SideSignBackend {

    public static let shared = SideSignBackend()

    private let portal = DeveloperPortal()
    private var authSession: AuthSession?

    public var session: Session? { authSession?.session }
    public var isLoggedIn: Bool { authSession != nil }

    private init() {}

    // MARK: 登录

    /// 用 SideSign 真实登录。2FA 通过回调与 UI 交互。
    /// - onChallenge: 需要验证码/选短信号时通知 UI
    /// - codeProvider: UI 提交验证码后唤醒（async 等待）
    public func signIn(
        email: String,
        password: String,
        onChallenge: @escaping @Sendable (Side2FAChallenge) -> Void,
        codeProvider: @escaping @Sendable () async throws -> String
    ) async throws {
        let anisetteURL = try AnisetteServerStore.url()
        let manager = AnisetteDataManager(mode: .remote(server: anisetteURL))
        let anisetteData = try await manager.fetchAnisetteData(identifier: UUID()).data

        let verificationHandler: DeveloperPortal.VerificationHandler = { request in
            onChallenge(Side2FAChallenge(from: request))
            switch request {
            case .selectDeliveryMethod(let preferred, _):
                switch preferred {
                case .trustedDevice: return .requestTrustedDevice
                case .sms:           return .requestSMS(phoneID: "")
                case .voice:         return .requestVoice(phoneID: "")
                }
            case .trustedDevice, .sms, .voice:
                return .verificationCode(try await codeProvider())
            }
        }

        let auth = try await portal.authenticate(
            appleID: email,
            password: password,
            anisetteData: anisetteData,
            xcodeVersion: "16.0",
            verificationHandler: verificationHandler
        )
        self.authSession = auth
    }

    public func signOut() { authSession = nil }

    // MARK: 签名（免费 Apple ID 开发证书）

    /// 给已解密+注入的 IPA 用免费 Apple ID 证书签名，返回签名后 IPA 路径。
    public func signIPA(
        ipa: URL,
        bundleID: String,
        progress: @escaping @Sendable (String) -> Void
    ) async throws -> URL {
        guard let auth = authSession else { throw SideSignError.notLoggedIn }
        let sess = auth.session

        progress("获取开发团队…")
        let teams = try await portal.fetchTeams(for: auth.account, session: sess)
        guard let team = teams.first else { throw SideSignError.noTeam }

        progress("申请开发证书…")
        let keyStore = try await portal.addCertificate(
            machineName: "AUML", type: .development, to: team, session: sess
        )
        let certID = keyStore.certificate.identifier ?? keyStore.certificate.serialNumberHex

        progress("注册设备…")
        let udid = deviceUDID()
        _ = try? await portal.registerDevice(
            name: "AUML Device", identifier: udid, type: .iPhone, team: team, session: sess
        )

        progress("创建 App ID…")
        let appID = try await portal.addAppID(
            withName: "AUML \(bundleID)", bundleIdentifier: bundleID, team: team, session: sess
        )

        progress("生成描述文件…")
        let profile = try await portal.createProvisioningProfile(
            name: "AUML \(bundleID)",
            appID: appID,
            certificateIDs: [certID],
            deviceIDs: [udid],
            team: team,
            session: sess
        )

        progress("解包 IPA…")
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("sidesign-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }
        try fm.unzipItem(at: ipa, to: work)
        guard let app = try fm.contentsOfDirectory(at: work.appendingPathComponent("Payload"),
                                                   includingPropertiesForKeys: nil)
                .first(where: { $0.pathExtension == "app" }) else {
            throw SideSignError.signFailed("IPA 里没有 .app")
        }

        progress("签名 Mach-O…")
        let signer = AppBundleSigner(team: team, keyStore: keyStore)
        try await signer.signApp(at: app, provisioningProfiles: [profile])

        progress("重新打包…")
        let out = fm.temporaryDirectory.appendingPathComponent("signed-\(UUID().uuidString).ipa")
        try fm.zipItem(at: work, to: out, compressionMethod: .deflate)
        progress("签名完成")
        return out
    }

    /// 用户自带 p12 + 描述文件重签：不联网、不消耗 Apple ID 开发者门户额度。
    /// 用 SideSign 的 KeyStore 解析 PKCS#12、ProvisioningProfile 解析 mobileprovision，
    /// 再交给同一个 CodeSigner 做 Mach-O 重签。profile 的 team/bundle 以用户导入的文件为准。
    public func signIPAWithCertificate(
        ipa: URL,
        p12: URL,
        provision: URL,
        password: String?,
        progress: @escaping @Sendable (String) -> Void
    ) async throws -> URL {
        progress("读取 p12 证书…")
        let p12Data = try Data(contentsOf: p12)
        let keyStore = try KeyStore(p12Data: p12Data, password: password ?? "")

        progress("读取描述文件…")
        let profileData = try Data(contentsOf: provision)
        let profile = try ProvisioningProfile(data: profileData)
        let team = Team(identifier: profile.teamIdentifier,
                        name: profile.teamName,
                        type: .free)

        progress("解包 IPA…")
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("certsign-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }
        try fm.unzipItem(at: ipa, to: work)
        guard let app = try fm.contentsOfDirectory(at: work.appendingPathComponent("Payload"),
                                                   includingPropertiesForKeys: nil)
                .first(where: { $0.pathExtension == "app" }) else {
            throw SideSignError.signFailed("IPA 里没有 .app")
        }

        progress("用证书重签 Mach-O…")
        let signer = AppBundleSigner(team: team, keyStore: keyStore)
        try await signer.signApp(at: app, provisioningProfiles: [profile])

        progress("重新打包…")
        let out = fm.temporaryDirectory.appendingPathComponent("signed-\(UUID().uuidString).ipa")
        try fm.zipItem(at: work, to: out, compressionMethod: .deflate)
        progress("签名完成")
        return out
    }

    private func deviceUDID() -> String {
        #if canImport(UIKit)
        return UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
        #else
        return UUID().uuidString
        #endif
    }
}

// MARK: - 2FA 挑战（给 UI）

public enum Side2FAChallenge: Sendable {
    case trustedDevice
    case sms(phones: [(id: String, number: String)])
    case voice(phones: [(id: String, number: String)])
    case selectMethod(preferred: String)

    init(from request: TwoFactorRequest) {
        switch request {
        case .trustedDevice: self = .trustedDevice
        case .sms(let phones, _, _):   self = .sms(phones: phones.map { (id: $0.id, number: $0.number) })
        case .voice(let phones, _, _): self = .voice(phones: phones.map { (id: $0.id, number: $0.number) })
        case .selectDeliveryMethod(let mode, _): self = .selectMethod(preferred: mode.rawValue)
        }
    }
}
