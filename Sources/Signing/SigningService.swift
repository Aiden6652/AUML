//  NebulaLauncher/Sources/Signing/SigningService.swift
//  两条签名路径的统一抽象（用户要求：Apple ID 签名 + 证书签名都要）。
//
//  底层 Rust core：SideStore/apple-private-apis (MPL-2.0)
//    - omnisette              生成 anisette 设备认证数据
//    - icloud-auth            GrandSlam SRP-6a + 2FA 登录
//    - apple-dev-apis         注册设备 / 建证书 / 生成 provisioning profile
//    - apple-codesign-wrapper 封装 apple-codesign 重签 IPA
//  两方案共用最后 codesign 一步，区别只在证书从哪来。

import Foundation

/// 签名凭证来源：两条路径
public enum SigningCredential {
    /// 路径 A：Apple ID 免费证书（App 内登录 + 2FA，动态签发证书/profile）
    case appleID
    /// 路径 B：用户自带证书（导入 .p12 + .mobileprovision）
    case certificate(p12: URL, provision: URL, password: String?)
}

public struct SigningAccount: Codable {
    public let email: String
    /// 只存会话 token，绝不存密码。
    public var sessionToken: String?
    public init(email: String) { self.email = email }
}

/// 签名进度（本地化 key 在 UI 层映射）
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

/// 签名服务协议：两个实现（AppleIDSigner / CertificateSigner）+ 一个 Rust FFI 适配层。
public protocol SigningService {
    /// 用给定凭证给 IPA 重签，返回签名后 IPA 的 URL。
    /// - Parameters:
    ///   - ipa: 待签 IPA（已下载且已解密）
    ///   - credential: 凭证来源
    ///   - bundleID: 目标 bundle id（AU 的原始 bundle id，保持一致以保留联机）
    ///   - progress: 进度回调（在主线程更新 UI）
    func sign(
        ipa: URL,
        credential: SigningCredential,
        bundleID: String,
        progress: @escaping (SigningStage) -> Void
    ) async throws -> URL
}

/// 签名错误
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
