//  NebulaLauncher/Sources/IPA/FairPlayBridge.swift
//  FairPlayCore C 库 Swift bridge（ipadn GPL-2.0-or-later → 本仓 AGPL-3.0 合规）。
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
    /// 解密 IPA：输入加密 IPA 路径，输出解密 IPA 路径。同步阻塞，放后台队列调。
    /// - Returns: 0=success, 1=not encrypted (copied), -1=failure
    public static func decrypt(
        input: URL,
        output: URL,
        progress: @escaping (String) -> Void
    ) -> DecryptResult {
        let box = LogBox(progress)
        let ctx = Unmanaged.passUnretained(box).toOpaque()
        // String → UnsafePointer<CChar> 必须用 withCString（@_silgen_name 不走 C 互操作隐式转换）
        let rc: Int32 = input.path.withCString { inPath in
            output.path.withCString { outPath in
                fp_decrypt_file(inPath, outPath, fpLogCallback, ctx)
            }
        }
        // 同步调用期间必须持有 box，回调里 takeUnretainedValue 才安全
        withExtendedLifetime(box) {}
        switch rc {
        case 0:  return .success
        case 1:  return .notEncrypted
        default: return .failure("fp_decrypt_file 返回 \(rc)")
        }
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
