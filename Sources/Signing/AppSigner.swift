//  AUML/Sources/Signing/AppSigner.swift
//  统一签名入口：Apple ID 路径和证书路径共用最后 codesign 一步。
//
//  底层 Rust core（SideStore/apple-private-apis, MPL-2.0）不在本仓库。
//  默认实现做完整的文件校验 + 明确的「core 未接入」报错，不伪造成功。
//  拿到 core 后：把 sign() 里的 throw 换成 FFI 调用即可，UI/流程无需改。

import Foundation

public final class AppSigner {

    /// 可替换的签名后端。默认 SideSign（Apple ID 免费证书）+ 证书路径仍待接入。
    public static var backend: any SigningService = SideSignService()

    public static func sign(
        ipa: URL,
        credential: SigningCredential,
        bundleID: String,
        progress: @escaping (SigningStage) -> Void
    ) async throws -> URL {
        // 前置校验（真实存在，core 接入后同样需要）
        guard FileManager.default.fileExists(atPath: ipa.path) else {
            throw SigningError.fileMissing("IPA")
        }
        switch credential {
        case .appleID(let session):
            guard !session.email.isEmpty else {
                throw SigningError.invalidCredential("Apple ID")
            }
        case .certificate(let p12, let provision, _):
            guard FileManager.default.fileExists(atPath: p12.path) else {
                throw SigningError.fileMissing("p12")
            }
            guard FileManager.default.fileExists(atPath: provision.path) else {
                throw SigningError.fileMissing("mobileprovision")
            }
        }
        return try await backend.sign(ipa: ipa, credential: credential,
                                      bundleID: bundleID, progress: progress)
    }
}

/// 默认签名后端：core 未接入时明确失败。
public struct StubSigningService: SigningService {
    public init() {}
    public func sign(ipa: URL, credential: SigningCredential, bundleID: String,
                     progress: @escaping (SigningStage) -> Void) async throws -> URL {
        switch credential {
        case .appleID:
            progress(.authenticating)
            throw BackendError.coreNotIntegrated("Apple ID 签名 (apple-private-apis Rust core)")
        case .certificate:
            progress(.signing)
            throw BackendError.coreNotIntegrated("证书重签 (apple-codesign-wrapper)")
        }
    }
}

/// SideSign 签名后端：Apple ID 免费证书走 SideSignBackend；证书路径暂用 User 导入的 p12（后续接 CodeSignKit）。
public struct SideSignService: SigningService {
    public init() {}

    public func sign(ipa: URL, credential: SigningCredential, bundleID: String,
                     progress: @escaping (SigningStage) -> Void) async throws -> URL {
        switch credential {
        case .appleID:
            return try await signWithAppleID(ipa: ipa, bundleID: bundleID, progress: progress)
        case .certificate(let p12, let provision, let password):
            return try await signWithCertificate(ipa: ipa, p12: p12,
                                                 provision: provision, password: password,
                                                 progress: progress)
        }
    }

    @MainActor
    private func signWithCertificate(ipa: URL, p12: URL, provision: URL,
                                     password: String?,
                                     progress: @escaping (SigningStage) -> Void) async throws -> URL {
        guard FileManager.default.fileExists(atPath: p12.path),
              FileManager.default.fileExists(atPath: provision.path) else {
            throw SigningError.fileMissing("证书文件")
        }
        progress(.signing)
        let signed = try await SideSignBackend.shared.signIPAWithCertificate(
            ipa: ipa, p12: p12, provision: provision, password: password
        ) { _ in }
        progress(.done)
        return signed
    }

    @MainActor
    private func signWithAppleID(ipa: URL, bundleID: String,
                                 progress: @escaping (SigningStage) -> Void) async throws -> URL {
        guard SideSignBackend.shared.isLoggedIn else { throw BackendError.needsLogin }
        progress(.signing)
        // signIPA 内部进度走 @Sendable 闭包，不捕获非 Sendable 的 progress；
        // 细分阶段统一报 .signing，完成/失败由调用方处理。
        let signed = try await SideSignBackend.shared.signIPA(ipa: ipa, bundleID: bundleID) { _ in }
        progress(.done)
        return signed
    }
}
