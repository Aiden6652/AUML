//  AUML/Sources/Signing/AppSigner.swift
//  统一签名入口：Apple ID 路径和证书路径共用最后 codesign 一步。
//
//  底层 Rust core（SideStore/apple-private-apis, MPL-2.0）不在本仓库。
//  默认实现做完整的文件校验 + 明确的「core 未接入」报错，不伪造成功。
//  拿到 core 后：把 sign() 里的 throw 换成 FFI 调用即可，UI/流程无需改。

import Foundation

public final class AppSigner {

    /// 可替换的签名后端。默认 stub。
    public static var backend: any SigningService = StubSigningService()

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
