//  NebulaLauncher/Sources/IPA/FairPlayBridge.swift
//  FairPlayCore C 库 Swift bridge（ipadn GPL-2.0-or-later → 本仓 GPL-3.0-only 兼容）。
//
//  FairPlayCore.c 用 mremap_encrypted()（无特权检查）让内核 fairplayd 解密 Mach-O，
//  cryptid=2 走 vm_map_apple_protected 路径不需 PROT_EXEC，纯用户态、不越狱。
//  SINF 由下载的 IPA 自带（SC_Info/<name>.sinf），FairPlayCore 只解 Mach-O 切片。
//
//  编译：FairPlayCore.c 直接加入 Xcode target 的 Compile Sources，
//  Header Search Paths 加 Vendor/FairPlayCore/include。

import Foundation

/// C 回调：把 FairPlayCore 的日志转发到 Swift
private let fpLogCallback: @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<CChar>?) -> Void = { ctx, msg in
    guard let msg = msg, let ctx = ctx else { return }
    let box = Unmanaged<LogBox>.fromOpaque(ctx).takeUnretainedValue()
    box.handler(String(cString: msg))
}

private final class LogBox {
    let handler: (String) -> Void
    init(_ h: @escaping (String) -> Void) { handler = h }
}

/// FairPlay 解密结果
public enum DecryptResult {
    case success           // 解密成功
    case notEncrypted      // 本来就没加密，原样复制
    case failure(String)

    var isOK: Bool {
        switch self { case .success, .notEncrypted: return true; case .failure: return false }
    }
}

public enum FairPlayBridge {
    /// 解密单个 Mach-O：输入 Mach-O 路径，输出解密后路径。同步阻塞，放后台队列调。
    /// 仅供单文件场景；IPA 请用 decryptIPA（fp_parse 只认 Mach-O，不认 zip）。
    /// - Returns: 0=success, 1=not encrypted (copied), -1=failure
    public static func decrypt(
        input: URL,
        output: URL,
        progress: @escaping (String) -> Void
    ) -> DecryptResult {
        let result = decryptOne(inputPath: input.path, outputPath: output.path, progress: progress)
        switch result {
        case 0:  return .success
        case 1:  return .notEncrypted
        default: return .failure("fp_decrypt_file 返回 \(result)")
        }
    }

    /// 解密整个 IPA：解压 → 逐 Mach-O 解密 → 重打包。
    /// FairPlayCore 的 fp_decrypt_file 内部 fp_parse 只解析 Mach-O 的 LC_ENCRYPTION_INFO，
    /// 直接把 IPA(zip) 传给它必然解析失败。SINF 由 IPA 自带的 SC_Info/<name>.sinf 提供，
    /// fairplayd 按 Mach-O 路径就近解析，所以解压到临时目录后路径关系天然成立。
    public static func decryptIPA(
        input: URL,
        output: URL,
        progress: @escaping (String) -> Void
    ) -> DecryptResult {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("fpdec-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: tmp) }

            progress("解压 IPA …")
            try fm.unzipItem(at: input, to: tmp)

            let payload = tmp.appendingPathComponent("Payload")
            guard let apps = try? fm.contentsOfDirectory(at: payload, includingPropertiesForKeys: nil),
                  let app = apps.first(where: { $0.pathExtension == "app" }) else {
                return .failure("IPA 里没有 Payload/*.app")
            }

            // 收集待解密的 Mach-O：主二进制 + Frameworks 下的所有文件
            var candidates: [URL] = []
            let info = NSDictionary(contentsOf: app.appendingPathComponent("Info.plist")) as? [String: Any]
            if let exe = info?["CFBundleExecutable"] as? String {
                candidates.append(app.appendingPathComponent(exe))
            }
            let fwDir = app.appendingPathComponent("Frameworks")
            if let fw = try? fm.contentsOfDirectory(at: fwDir, includingPropertiesForKeys: nil) {
                candidates.append(contentsOf: fw)
            }
            guard !candidates.isEmpty else { return .failure("未找到主二进制") }

            var decryptedAny = false
            var failure: String?
            for macho in candidates {
                guard fm.fileExists(atPath: macho.path) else { continue }
                // fp_is_macho 认 thin/fat 头，非 Mach-O 资源直接跳过
                guard macho.path.withCString({ fp_is_macho($0) }) else { continue }
                progress("解密 \(macho.lastPathComponent) …")
                // in == out：C 层走 .fptmp 中转再 rename，支持原地解密
                let rc = decryptOne(inputPath: macho.path, outputPath: macho.path, progress: progress)
                switch rc {
                case 0:
                    decryptedAny = true
                    progress("  已解密 \(macho.lastPathComponent)")
                case 1:
                    progress("  \(macho.lastPathComponent) 未加密，跳过")
                default:
                    failure = "\(macho.lastPathComponent) 解密失败 (rc=\(rc))"
                }
                if failure != nil { break }
            }
            if let failure { return .failure(failure) }

            // [fix] 全部 Mach-O 都已解密（cryptid=0）时，绝不重打包：
            //   zipItem 会丢掉原包的符号链接/文件权限/扩展属性/codesign resource envelope，
            //   已解密 IPA 被二次解压+重打包后会签名损坏装不上。
            //   对齐 ipadn 原版 FairPlayDecryptor 的 alreadyPlain 分支——原样透传。
            if !decryptedAny {
                progress("所有 Mach-O 均已解密，原样使用（不重打包）")
                if fm.fileExists(atPath: output.path) { try? fm.removeItem(at: output) }
                try Data(contentsOf: input).write(to: output)
                return .notEncrypted
            }

            progress("重新打包 IPA …")
            try fm.zipItem(at: tmp, to: output, compressionMethod: .deflate)
            return .success
        } catch {
            return .failure("解密流程异常: \(error.localizedDescription)")
        }
    }

    /// 单个 Mach-O 解密的底层封装（同步）。
    private static func decryptOne(
        inputPath: String,
        outputPath: String,
        progress: @escaping (String) -> Void
    ) -> Int32 {
        let box = LogBox(progress)
        let ctx = Unmanaged.passUnretained(box).toOpaque()
        // String → UnsafePointer<CChar> 必须用 withCString（@_silgen_name 不走 C 互操作隐式转换）
        let rc: Int32 = inputPath.withCString { inPath in
            outputPath.withCString { outPath in
                fp_decrypt_file(inPath, outPath, fpLogCallback, ctx)
            }
        }
        // 同步调用期间必须持有 box，回调里 takeUnretainedValue 才安全
        withExtendedLifetime(box) {}
        return rc
    }
}

// C 函数声明（FairPlayCore.h 里 fp_log_t 是函数指针）
@_silgen_name("fp_decrypt_file")
private func fp_decrypt_file(
    _ inPath: UnsafePointer<CChar>,
    _ outPath: UnsafePointer<CChar>,
    _ log: (@convention(c) (UnsafeMutableRawPointer?, UnsafePointer<CChar>?) -> Void)?,
    _ ctx: UnsafeMutableRawPointer?
) -> Int32

@_silgen_name("fp_is_macho")
private func fp_is_macho(_ path: UnsafePointer<CChar>) -> Bool
