//  AUML/Sources/Signing/SigningService.swift
//  两条签名路径的统一抽象（用户要求：Apple ID 签名 + 证书签名都要）。
//
//  底层 Rust core：SideStore/apple-private-apis (MPL-2.0)
//    - omnisette              生成 anisette 设备认证数据
//    - icloud-auth            GrandSlam SRP-6a + 2FA
//    - apple-dev-apis         注册设备 / 建证书 / 生成 provisioning profile
//    - apple-codesign-wrapper 重签 IPA
//  该 core 不在本仓库；默认实现明确报「未接入」，拿到 core 后替换 AppSigner 内部即可。

import Foundation

/// 签名凭证来源：两条路径
public enum SigningCredential {
    /// 路径 A：Apple ID 免费证书（与下载共用 AppleIDSession 的会话）
    case appleID(session: AppleSession)
    /// 路径 B：用户自带证书（导入 .p12 + .mobileprovision）
    case certificate(p12: URL, provision: URL, password: String?)
}

public struct SigningAccount: Codable {
    public let email: String
    public var sessionToken: String?
    public init(email: String) { self.email = email }
}

/// 签名进度
public enum SigningStage: Sendable {
    case authenticating
    case twoFactorRequired
    case registeringDevice
    case creatingCertificate
    case generatingProfile
    case signing
    case installing
    case done
    case failed(String)

    var localizationKey: String {
        switch self {
        case .authenticating:      return "sign.stage.auth"
        case .twoFactorRequired:   return "sign.stage.2fa"
        case .registeringDevice:   return "sign.stage.device"
        case .creatingCertificate: return "sign.stage.cert"
        case .generatingProfile:   return "sign.stage.profile"
        case .signing:             return "sign.stage.signing"
        case .installing:          return "sign.stage.installing"
        case .done:                return "sign.stage.done"
        case .failed:              return "sign.stage.failed"
        }
    }
}

/// 签名服务协议
@MainActor
public protocol SigningService {
    func sign(
        ipa: URL,
        credential: SigningCredential,
        bundleID: String,
        progress: @escaping (SigningStage) -> Void
    ) async throws -> URL
}

public enum SigningError: LocalizedError {
    case invalidCredential(String)
    case appleAuthFailed(String)
    case twoFactorInvalid
    case rustCore(String)
    case fileMissing(String)
    case codesignFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidCredential(let s): return "凭证无效: \(s)"
        case .appleAuthFailed(let s):   return "Apple ID 登录失败: \(s)"
        case .twoFactorInvalid:         return "验证码错误"
        case .rustCore(let s):          return "签名核心错误: \(s)"
        case .fileMissing(let s):       return "文件缺失: \(s)"
        case .codesignFailed(let s):    return "重签失败: \(s)"
        }
    }
}
