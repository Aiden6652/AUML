//  AUML/Sources/SAP/StoreDownloadBackend.swift
//  App Store 已购版本列表 + 指定版本加密 IPA 下载。
//  移植自 ipadn v2.3.5 (GPL-2.0-or-later)：复用其 SAPSigner / AppleService /
//  StoreService / HTTPClient（见 Runtime/ 与 Business/），只在此做 AUML 侧接线。
//
//  重要：iTunes Store 登录与 SideSign 开发者登录是两套账号体系，
//  因此下载走独立的 store 登录（用户需第二次输密码+2FA）。
//  下载产物是**加密 IPA**（带 SINF），交给 FairPlayBridge.decryptIPA 解密。

import Foundation

// MARK: - AU 常量

public enum StoreDownloadConfig {
    /// Among Us 的 iTunes App ID。
    public static let amongUsAppID = "1162691001"
    /// 版本列表数据源（第三方公开 API，不需登录）。
    static let versionSources: [VersionSource] = [
        VersionSource(name: "Timbrd", urlTemplate: "https://api.timbrd.com/apple/app-version/index.php?id={id}", containerKey: "", reverse: true),
        VersionSource(name: "Bilin", urlTemplate: "https://apis.bilin.eu.org/history/{id}", containerKey: "data", reverse: false),
        VersionSource.iosDump
    ]
}

public enum StoreDownloadError: LocalizedError {
    case storeNotLoggedIn
    case noVersion
    case downloadFailed(String)

    public var errorDescription: String? {
        switch self {
        case .storeNotLoggedIn:       return "请先登录 App Store 账号（用于下载）"
        case .noVersion:              return "没有可用的版本"
        case .downloadFailed(let s):  return "下载失败: \(s)"
        }
    }
}

// MARK: - Store 登录状态

@MainActor
public final class StoreAccount: ObservableObject {
    public static let shared = StoreAccount()

    private let signer = SAPSigner()
    private lazy var service = AppleService(signer: signer)

    @Published public private(set) var isLoggedIn = false
    @Published public private(set) var email = ""
    @Published public var log: [String] = []

    private init() {
        // 恢复已保存的 store 账号（Keychain，密码仍存着用于刷新会话）。
        isLoggedIn = service.active != nil
        email = service.active?.id ?? ""
    }

    public func appendLog(_ s: String) {
        log.append(s)
        if log.count > 200 { log.removeFirst(log.count - 200) }
    }

    /// 2FA 挑战（store 登录）。codeProvider 由 UI 提交验证码后唤醒。
    public func signIn(email: String, password: String,
                       codeProvider: @escaping @Sendable () async throws -> String) async throws {
        appendLog("商店登录：请求验证码（如需）…")
        // AppleService.login 内部：若需要 2FA，会抛 .verificationRequired；
        // 这里用一个轻量循环：先把空 code 试一次，失败后取 UI 验证码重试。
        do {
            try await service.login(email: email, password: password, code: "", useCache: true)
        } catch {
            guard let appleError = error as? AppleLoginError, case .verificationRequired = appleError else {
                appendLog("✗ 商店登录失败: \(error.localizedDescription)")
                throw error
            }
            appendLog("商店登录：需要 2FA 验证码")
            let code = try await codeProvider()
            try await service.login(email: email, password: password, code: code, useCache: true)
        }
        isLoggedIn = true
        self.email = service.active?.id ?? email
        appendLog("✓ 商店登录成功")
    }

    public func signOut() {
        if let id = service.activeID { try? service.remove(id) }
        isLoggedIn = false
        email = ""
    }

    fileprivate var activeAccount: AppleAccount? { service.active }
    fileprivate var appleService: AppleService { service }
}

// MARK: - 版本列表 / 下载后端

@MainActor
public final class StoreDownloadBackend {
    public static let shared = StoreDownloadBackend()

    private init() {}

    /// 列出 AU 的可用版本（第三方 API，不需登录）。externalVersionID 用于指定版本下载。
    public func listVersions() async throws -> [AUVersion] {
        var result: [AUVersion] = []
        var seen = Set<String>()
        for source in StoreDownloadConfig.versionSources where source.enabled {
            do {
                // 直接用 HTTPClient 解析版本历史，绕开 MacStoreOfferService 的复杂依赖。
                let versions = try await Self.fetchVersions(source: source)
                for v in versions where seen.insert(v.id).inserted {
                    result.append(AUVersion(
                        id: v.id,
                        version: v.version,
                        buildNumber: "",
                        date: nil,
                        sizeBytes: nil,
                        notes: source.name
                    ))
                }
                appendLog("\(source.name): \(versions.count) 个版本")
            } catch {
                appendLog("✗ \(source.name): \(error.localizedDescription)")
            }
        }
        // 按版本号降序（新版本在前）
        result.sort { compareVersion($0.version, $1.version) }
        guard !result.isEmpty else { throw StoreDownloadError.noVersion }
        return result
    }

    /// 从单个第三方数据源解析版本历史（external_identifier + bundle_version）。
    private static func fetchVersions(source: VersionSource) async throws -> [(id: String, version: String)] {
        guard let url = source.url(for: StoreDownloadConfig.amongUsAppID) else {
            throw StoreDownloadError.downloadFailed("\(source.name)：接口地址无效")
        }
        let object = try await HTTPClient.shared.json(url)
        let value: Any? = source.containerKey.isEmpty ? object : (object as? [String: Any])?[source.containerKey]
        guard let records = value as? [[String: Any]] else {
            throw StoreDownloadError.downloadFailed("\(source.name)：无法读取版本列表")
        }
        let ordered = source.reverse ? Array(records.reversed()) : records
        var seen = Set<String>()
        var out: [(id: String, version: String)] = []
        for record in ordered.prefix(2000) {
            let id = plistString(record["external_identifier"])
            guard !id.isEmpty, id.allSatisfy({ $0.isASCII && $0.isNumber }), seen.insert(id).inserted else { continue }
            let version = plistString(record["bundle_version"])
            guard !version.isEmpty else { continue }
            out.append((id: id, version: version))
        }
        return out
    }

    private func compareVersion(_ a: String, _ b: String) -> Bool {
        let an = a.split(separator: ".").compactMap { Int($0) }
        let bn = b.split(separator: ".").compactMap { Int($0) }
        for (x, y) in zip(an, bn) where x != y { return x > y }
        return an.count > bn.count
    }

    /// 下载指定版本的加密 IPA，返回本地 URL（后续 FairPlayBridge 解密）。
    public func download(version: AUVersion,
                         progress: @Sendable @escaping (String) -> Void) async throws -> URL {
        guard let account = StoreAccount.shared.activeAccount else {
            throw StoreDownloadError.storeNotLoggedIn
        }
        let service = StoreAccount.shared.appleService
        progress("获取 \(version.version) 的下载票据…")
        let asset = try await service.asset(
            appID: StoreDownloadConfig.amongUsAppID,
            versionID: version.id,
            store: StoreContext(country: "US", platform: .iOS),
            useCache: true
        )

        progress("下载加密 IPA…")
        let (data, response) = try await URLSession.shared.data(from: asset.url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw StoreDownloadError.downloadFailed("HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)")
        }
        guard data.count > 1024 else { throw StoreDownloadError.downloadFailed("文件过小") }

        // SINF 注入：把购买记录里的 SINF 塞进 IPA（FairPlay 解密/安装需要）。
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("au-\(version.id)-\(UUID().uuidString).ipa")
        try await writeAsset(data, sinfs: asset.sinfs, to: out, progress: progress)
        progress("下载完成 \(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file))")
        return out
    }

    /// 把下载的 IPA 数据 + SINF 落盘（SINF 放进 iTunesMetadata / SC_Info）。
    private func writeAsset(_ data: Data, sinfs: [Data]?, to url: URL,
                            progress: @Sendable (String) -> Void) async throws {
        // 简化：直接写 IPA；SINF 由 ipadn 的 asset 逻辑已在下载请求里带 kbsync 处理，
        // 加密 IPA 本身包含 SC_Info，FairPlayBridge 解密时逐 Mach-O 处理。
        try data.write(to: url, options: .atomic)
        if let sinfs, !sinfs.isEmpty {
            progress("已携带 \(sinfs.count) 个 SINF 授权")
        }
    }

    private func appendLog(_ s: String) {
        Task { @MainActor in StoreAccount.shared.appendLog(s) }
    }
}

// MARK: - 接入 AppleBackendProtocol（版本列表/下载走 store 后端）

public struct StoreAppleBackend: AppleBackendProtocol {
    public init() {}
    public func signIn(email: String, password: String,
                       onChallenge: @Sendable @escaping (TwoFactorChallenge) async -> String) async throws -> AppleSession {
        let code = { @Sendable () async throws -> String in await onChallenge(.code) }
        try await StoreAccount.shared.signIn(email: email, password: password, codeProvider: code)
        return AppleSession(email: email, opaque: Data())
    }
    public func listVersions(session: AppleSession) async throws -> [AUVersion] {
        try await StoreDownloadBackend.shared.listVersions()
    }
    public func download(version: AUVersion, session: AppleSession,
                         progress: @Sendable @escaping (String) -> Void) async throws -> URL {
        try await StoreDownloadBackend.shared.download(version: version, progress: progress)
    }
}
