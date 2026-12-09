//  AUML/Sources/IPA/IPAProvider.swift
//  解密 + 注入 loader + 原生安装。
//
//  移植来源：ipadn (GPL-2.0-or-later)
//   - FairPlayCore.c：mremap_encrypted() 无特权检查，cryptid=2 走 vm_map_apple_protected。
//     纯用户态、不越狱、无电脑。已编进 App，Swift 通过 bridge 调。
//  下载改为走 AppleIDSession.backend.download（选版本），见 AppleIDSession.swift。
//  原生安装走可替换 InstallBackend（ipadn NativeInstall Rust core 不在仓库）。

import Foundation

public enum IPAError: LocalizedError {
    case decryptFailed(String)
    case installFailed(String)

    public var errorDescription: String? {
        switch self {
        case .decryptFailed(let s):  return "解密失败: \(s)"
        case .installFailed(let s):  return "安装失败: \(s)"
        }
    }
}

public final class IPAProvider {
    public static let shared = IPAProvider()
    private init() {}

    /// 未越狱解密：调 FairPlayCore 的 mremap_encrypted 路径。
    public func decrypt(_ encryptedIPA: URL, _ progress: @escaping (String) -> Void) async throws -> URL {
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("decrypted-\(UUID().uuidString).ipa")
        let result = FairPlayBridge.decryptIPA(input: encryptedIPA, output: out, progress: progress)
        switch result {
        case .success, .notEncrypted:
            return out
        case .failure(let msg):
            throw IPAError.decryptFailed(msg)
        }
    }

    /// 注入 loader dylib：先拷 dylib 进 .app/Frameworks，再插 LC_LOAD_DYLIB。
    public func injectLoader(
        ipa: URL,
        loaderDylib: URL,
        progress: @escaping (String) -> Void
    ) async throws -> URL {
        let dylibName = loaderDylib.lastPathComponent
        let staged = FileManager.default.temporaryDirectory
            .appendingPathComponent("withdylib-\(UUID().uuidString).ipa")
        progress("拷贝 \(dylibName) → Frameworks/")
        try await DylibInjector.addDylib(ipa: ipa, dylib: loaderDylib, dylibName: dylibName, output: staged)

        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("injected-\(UUID().uuidString).ipa")
        progress("插入 LC_LOAD_DYLIB")
        try await DylibInjector.inject(ipa: staged, dylibRelativePath: "Frameworks/\(dylibName)", output: out)
        return out
    }
}

// MARK: - 原生安装（可替换后端）

public protocol InstallBackendProtocol: Sendable {
    func install(signedIPA: URL, bundleID: String,
                 progress: @Sendable @escaping (String) -> Void) async throws
}

public struct StubInstallBackend: InstallBackendProtocol {
    public init() {}
    public func install(signedIPA: URL, bundleID: String,
                        progress: @Sendable @escaping (String) -> Void) async throws {
        throw BackendError.coreNotIntegrated(
            "原生安装：需 LocalDevVPN entitlement + Rust NativeInstall dylib。AUML 已产出 signed IPA，请用 SideStore / AltStore 安装"
        )
    }
}

public final class InstallService {
    public static var backend: any InstallBackendProtocol = StubInstallBackend()

    /// 用 LocalDevVPN + minimuxer 的 installd 通道原生安装（保留 App Store 更新能力）。
    public static func install(_ signedIPA: URL, _ progress: @escaping (String) -> Void) async throws {
        try await backend.install(signedIPA: signedIPA, bundleID: LaunchFlow.auBundleID, progress: progress)
    }
}
