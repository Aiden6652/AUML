//  NebulaLauncher/Sources/Signing/AppSigner.swift
//  统一签名入口：Apple ID 路径和证书路径共用最后 codesign 一步。
//
//  底层 Rust core：SideStore/apple-private-apis (MPL-2.0)
//   - Apple ID 路径：omnisette → icloud-auth(SRP+2FA) → apple-dev-apis(设备/证书/profile) → codesign
//   - 证书路径：用户导入 p12+provision → codesign（跳过登录）
//  两方案只差"证书从哪来"，codesign 都走 apple-codesign-wrapper。

import Foundation

public final class AppSigner {
    /// Rust FFI 适配层占位（编译时链接 apple-private-apis staticlib）
    /// 真实实现：把四个 crate 编成 libapple_private.a，Swift 通过 @_silgen_name 或
    /// 生成的 Swift interface 调用。见 docs/ARCHITECTURE.md。

    public static func sign(
        ipa: URL,
        credential: SigningCredential,
        bundleID: String,
        progress: @escaping (SigningStage) -> Void
    ) async throws -> URL {
        switch credential {
        case .appleID:
            // 1. omnisette 生成 anisette 设备认证数据
            progress(.authenticating)
            // 2. icloud-auth SRP-6a 登录 + 2FA（2FA 需要 UI 交互，见下方 note）
            // 3. apple-dev-apis 注册设备 / 建证书 / 生成 profile
            progress(.registeringDevice)
            progress(.creatingCertificate)
            progress(.generatingProfile)
            // 4. apple-codesign-wrapper 重签
            progress(.signing)
        case .certificate(let p12, let provision, _):
            guard FileManager.default.fileExists(atPath: p12.path) else {
                throw SigningError.fileMissing("p12")
            }
            guard FileManager.default.fileExists(atPath: provision.path) else {
                throw SigningError.fileMissing("mobileprovision")
            }
            progress(.signing)
        }
        throw SigningError.rustCore("签名 Rust core 待接入 apple-private-apis")
    }
}

// note: 2FA 需要弹出输入框让用户填验证码（Localizable key: sign.stage.2fa / sign.twofa.confirm）。
// 实现时把 icloud-auth 的 2FA challenge 回调接到 UI：MainView 里加 alert，
// 用户提交后调 rust FFI 的 submit_2fa_code。
