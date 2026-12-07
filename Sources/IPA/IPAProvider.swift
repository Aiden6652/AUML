//  NebulaLauncher/Sources/IPA/IPAProvider.swift
//  下载 + 未越狱解密 + 原生安装。
//
//  移植来源：ipadn (GPL-2.0-or-later，可并入 AGPL-3.0)
//   - FairPlayCore/fairplaycore.c：762 行纯 C，mremap_encrypted() 无特权检查，
//     cryptid=2 走 vm_map_apple_protected 路径，不需 PROT_EXEC，只需把 SINF 放 Mach-O 旁。
//     纯用户态、不越狱、无电脑。→ 直接编进 App，Swift 通过 bridge 调。
//   - TestFlightKit/：账号登录 + IPA 下载。
//   - NativeInstall/（Rust）：配对 + 原生安装。
//
//  当前是接口骨架，FairPlayCore.c / 下载逻辑待移植（见 docs/ARCHITECTURE.md）。

import Foundation

public enum IPAError: LocalizedError {
    case downloadFailed(String)
    case decryptFailed(String)
    case installFailed(String)
    case notImplemented(String)

    public var errorDescription: String? {
        switch self {
        case .downloadFailed(let s): return "下载失败: \(s)"
        case .decryptFailed(let s):  return "解密失败: \(s)"
        case .installFailed(let s):  return "安装失败: \(s)"
        case .notImplemented(let s): return "尚未实现: \(s)"
        }
    }
}

public final class IPAProvider {
    public static let shared = IPAProvider()
    private init() {}

    /// 用用户 Apple ID 已购记录下载 AU IPA（加密），返回本地路径。
    /// 真实实现：移植 ipadn TestFlightKit + App Store 下载协议。
    public func downloadAmongUs(_ progress: @escaping (String) -> Void) async throws -> URL {
        // TODO: 接 ipadn 下载 core（账号 token → 已购项目 → 下载 encrypted IPA）
        throw IPAError.notImplemented("IPA 下载待移植 ipadn TestFlightKit")
    }

    /// 未越狱解密：调 FairPlayCore 的 mremap_encrypted 路径。
    /// FairPlayCore.c 已编进 App，纯用户态、不需越狱。
    public func decrypt(_ encryptedIPA: URL, _ progress: @escaping (String) -> Void) async throws -> URL {
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("decrypted-\(UUID().uuidString).ipa")
        let result = FairPlayBridge.decrypt(input: encryptedIPA, output: out, progress: progress)
        switch result {
        case .success, .notEncrypted:
            return out
        case .failure(let msg):
            throw IPAError.decryptFailed(msg)
        }
    }

    /// 注入 loader dylib：先拷 dylib 进 .app/Frameworks，再插 LC_LOAD_DYLIB。
    /// 用户确认：注入 loader dylib 不算"改 IPA"。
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

public final class InstallService {
    /// 用 LocalDevVPN + minimuxer 的 installd 通道原生安装（保留 App Store 更新能力）。
    public static func install(_ signedIPA: URL, _ progress: @escaping (String) -> Void) async throws {
        // TODO: 接 ipadn NativeInstall（Rust，idevice）
        throw IPAError.notImplemented("原生安装待移植 ipadn NativeInstall")
    }
}
