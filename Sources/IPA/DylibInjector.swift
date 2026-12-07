//  NebulaLauncher/Sources/IPA/DylibInjector.swift
//  纯 Swift Mach-O dylib 注入器：给主二进制插 LC_LOAD_DYLIB，保持文件大小不变。
//
//  算法来自 optool (BSD-2-Clause) insertLoadEntryIntoBinary：
//   - 利用 load commands 之后的 padding 区写入新 command（不改文件总大小，避免破坏 offset）
//   - 更新 mach_header.ncmds / sizeofcmds
//   - 处理 fat binary 的每个 thin slice（arm64 + arm64e）
//  注入后必须重签（见 AppSigner）。
//
//  用户确认：注入 loader dylib 不算"改 IPA"（指的是不改 AU 原始代码/逻辑）。

import Foundation
import ZIPFoundation

public enum InjectError: LocalizedError {
    case notMachO(String)
    case noRoom(String)
    case alreadyInjected
    case badFatBinary
    case fileIO(String)

    public var errorDescription: String? {
        switch self {
        case .notMachO(let s):     return "不是合法 Mach-O: \(s)"
        case .noRoom(let s):       return "load commands 后无足够 padding: \(s)"
        case .alreadyInjected:     return "dylib 已注入过"
        case .badFatBinary:        return "fat 二进制解析失败"
        case .fileIO(let s):       return "文件读写失败: \(s)"
        }
    }
}

public final class DylibInjector {

    // MARK: - Mach-O 常量
    private static let MH_MAGIC_64: UInt32 = 0xfeedfacf
    private static let FAT_MAGIC: UInt32 = 0xcafebabe
    private static let FAT_MAGIC_64: UInt32 = 0xcafebabf
    private static let LC_LOAD_DYLIB: UInt32 = 0xc
    private static let CPU_ARCH_ABI64: UInt32 = 0x01000000
    private static let CPU_TYPE_ARM64: UInt32 = CPU_ARCH_ABI64 | 12

    /// 给 IPA 的的主二进制注入 dylib。
    /// - Parameters:
    ///   - ipa: 已解密的 IPA
    ///   - dylibRelativePath: dylib 在 .app 内的相对路径，如 "Frameworks/libnebula.dylib"
    ///   - output: 输出 IPA
    public static func inject(
        ipa: URL,
        dylibRelativePath: String,
        output: URL
    ) async throws {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("inject-\(UUID().uuidString)")
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmp) }

        // 1. 解包 IPA
        try unzip(ipa, to: tmp)

        // 2. 找 .app 和主二进制
        let payload = tmp.appendingPathComponent("Payload")
        let appDirs = try fm.contentsOfDirectory(at: payload, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "app" }
        guard let app = appDirs.first else { throw InjectError.notMachO("IPA 里没有 .app") }
        let infoPlist = app.appendingPathComponent("Info.plist")
        let info = try NSDictionary(contentsOf: infoPlist, error: ()) as? [String: Any]
        let exeName = info?["CFBundleExecutable"] as? String ?? app.deletingPathExtension().lastPathComponent
        let binary = app.appendingPathComponent(exeName)

        // 3. 拷 dylib 到 .app/Frameworks（调用方需先把 dylib 放进 IPA 或这里传入）
        //    dylib 来源见 addDylibToIPA；这里只负责插 load command。

        // 4. 读主二进制，注入
        var data = try Data(contentsOf: binary)
        try injectIntoMachO(data: &data, dylibPath: "@executable_path/" + dylibRelativePath)
        try data.write(to: binary)

        // 5. 重新打包 IPA
        try zip(tmp, to: output)  // tmp 是包含 Payload/ 的父目录
    }

    /// 把外部 dylib 文件放进 IPA 的 .app/Frameworks（注入前的准备步骤）
    public static func addDylib(
        ipa: URL,
        dylib: URL,
        dylibName: String,
        output: URL
    ) async throws {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("adddylib-\(UUID().uuidString)")
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmp) }
        try unzip(ipa, to: tmp)
        let payload = tmp.appendingPathComponent("Payload")
        guard let app = try fm.contentsOfDirectory(at: payload, includingPropertiesForKeys: nil)
            .first(where: { $0.pathExtension == "app" }) else { throw InjectError.notMachO("无 .app") }
        let frameworks = app.appendingPathComponent("Frameworks")
        try fm.createDirectory(at: frameworks, withIntermediateDirectories: true)
        try fm.copyItem(at: dylib, to: frameworks.appendingPathComponent(dylibName))
        try zip(tmp, to: output)  // tmp 是包含 Payload/ 的父目录
    }

    // MARK: - Mach-O 注入核心

    /// 对一份 Mach-O 数据插入 LC_LOAD_DYLIB（支持 fat / thin）
    private static func injectIntoMachO(data: inout Data, dylibPath: String) throws {
        let magic = data.withUnsafeBytes { $0.load(as: UInt32.self) }
        switch magic {
        case FAT_MAGIC, FAT_MAGIC_64:
            try injectFat(data: &data, dylibPath: dylibPath, is64: magic == FAT_MAGIC_64)
        case MH_MAGIC_64:
            try injectThin(data: &data, offset: 0, dylibPath: dylibPath)
        default:
            throw InjectError.notMachO(String(format: "magic=0x%x", magic))
        }
    }

    private static func injectFat(data: inout Data, dylibPath: String, is64: Bool) throws {
        // fat_header: magic(4) + nfat_arch(4)，随后 nfat_arch 个 fat_arch
        let nfat = data.withUnsafeBytes { $0.load(fromByteOffset: 4, as: UInt32.self) }
        guard nfat > 0, nfat < 32 else { throw InjectError.badFatBinary }

        // 先读出所有 (offset, size)，避免边改边偏移
        struct Slice { let offset: UInt64; let size: UInt64 }
        var slices: [Slice] = []
        for i in 0..<Int(nfat) {
            let archOff = 8 + i * (is64 ? 32 : 20)
            let (off, sz) = data.withUnsafeBytes { p -> (UInt64, UInt64) in
                if is64 {
                    // fat_arch_64: cputype(4) cpusubtype(4) offset(8) size(8) align(4) reserved(4)
                    let o = p.load(fromByteOffset: archOff + 8, as: UInt64.self)
                    let s = p.load(fromByteOffset: archOff + 16, as: UInt64.self)
                    return (o, s)
                } else {
                    // fat_arch: cputype(4) cpusubtype(4) offset(4) size(4) align(4)
                    let o = UInt64(p.load(fromByteOffset: archOff + 8, as: UInt32.self))
                    let s = UInt64(p.load(fromByteOffset: archOff + 12, as: UInt32.self))
                    return (o, s)
                }
            }
            slices.append(Slice(offset: off, size: sz))
        }
        for s in slices {
            try injectThin(data: &data, offset: Int(s.offset), dylibPath: dylibPath)
        }
    }

    private static func injectThin(data: inout Data, offset: Int, dylibPath: String) throws {
        // mach_header_64: magic(4) cputype(4) cpusubtype(4) filetype(4) ncmds(4) sizeofcmds(4) flags(4) reserved(4) = 32
        let headerSize = 32
        guard data.count >= offset + headerSize else { throw InjectError.notMachO("header 越界") }

        let ncmds = Int(data.withUnsafeBytes { $0.load(fromByteOffset: offset + 16, as: UInt32.self) })
        let sizeofcmds = Int(data.withUnsafeBytes { $0.load(fromByteOffset: offset + 20, as: UInt32.self) })

        // 遍历 load commands，检查是否已注入，并找最后一个 command 末尾
        var cursor = offset + headerSize
        var lastEnd = cursor
        for _ in 0..<ncmds {
            guard cursor + 8 <= data.count else { throw InjectError.notMachO("load command 越界") }
            let cmd = data.withUnsafeBytes { $0.load(fromByteOffset: cursor, as: UInt32.self) }
            let cmdsize = Int(data.withUnsafeBytes { $0.load(fromByteOffset: cursor + 4, as: UInt32.self) })
            guard cmdsize >= 8 else { throw InjectError.notMachO("cmdsize 非法") }
            if cmd == LC_LOAD_DYLIB {
                // 简单检查：读 name 判断是否同路径
                let nameOff = data.withUnsafeBytes { $0.load(fromByteOffset: cursor + 16, as: UInt32.self) }
                let nameStart = cursor + Int(nameOff)
                if nameStart < cursor + cmdsize, nameStart < data.count {
                    let maxLen = min(cursor + cmdsize - nameStart, data.count - nameStart)
                    let existing = data.subdata(in: nameStart..<(nameStart + maxLen))
                    if let s = String(data: existing, encoding: .utf8), s.hasPrefix(dylibPath) {
                        return // 已注入，幂等
                    }
                }
            }
            cursor += cmdsize
            lastEnd = cursor
        }

        // 构造 LC_LOAD_DYLIB (dylib_command + name)
        // struct dylib_command { cmd(4) cmdsize(4) dylib { name.offset(4) timestamp(4) current_version(4) compatibility_version(4) } }
        let dylibCommandSize = 24
        let nameLen = dylibPath.utf8.count + 1  // + NUL
        let rawLen = dylibCommandSize + nameLen
        let paddedLen = (rawLen + 7) & ~7      // 8 字节对齐
        let cmdsEnd = offset + headerSize + sizeofcmds

        // 检查 padding 区是否为空（optool 做法：不能覆盖已有字节）
        guard cmdsEnd + paddedLen <= data.count else { throw InjectError.noRoom("超出文件末尾") }
        let occupant = data.subdata(in: cmdsEnd..<(cmdsEnd + paddedLen))
        if occupant.contains(where: { $0 != 0 }) {
            throw InjectError.noRoom("load commands 后有非零数据")
        }

        var command = Data(count: paddedLen)
        command.withUnsafeMutableBytes { p in
            p.storeBytes(of: LC_LOAD_DYLIB, as: UInt32.self)                    // cmd
            p.storeBytes(of: UInt32(paddedLen), toByteOffset: 4, as: UInt32.self) // cmdsize
            p.storeBytes(of: UInt32(dylibCommandSize), toByteOffset: 8, as: UInt32.self) // name.offset
            p.storeBytes(of: UInt32(2), toByteOffset: 12, as: UInt32.self)      // timestamp
            // current_version(16) / compatibility_version(20) 保持 0
        }
        if let nameData = dylibPath.data(using: .utf8) {
            command.replaceSubrange(dylibCommandSize..<(dylibCommandSize + nameData.count), with: nameData)
        }

        // 在 cmdsEnd 处腾出空间并插入 command（用 padding，文件总长不变）
        data.replaceSubrange(cmdsEnd..<cmdsEnd, with: command)
        // 从 padding 尾部删掉等长字节，保持文件大小不变
        let removeStart = cmdsEnd + paddedLen
        data.removeSubrange(removeStart..<(removeStart + paddedLen))

        // 更新 header: ncmds += 1, sizeofcmds += paddedLen
        data.withUnsafeMutableBytes { p in
            let oldNcmds = p.load(fromByteOffset: offset + 16, as: UInt32.self)
            let oldSize = p.load(fromByteOffset: offset + 20, as: UInt32.self)
            p.storeBytes(of: oldNcmds + 1, toByteOffset: offset + 16, as: UInt32.self)
            p.storeBytes(of: oldSize + UInt32(paddedLen), toByteOffset: offset + 20, as: UInt32.self)
        }
        _ = lastEnd
    }

    // MARK: - zip / unzip（ZIPFoundation MIT，纯 Swift，iOS 沙箱可用）
    // 注意：iOS 沙箱没有 /usr/bin/unzip / zip，绝不能用 Process。

    private static func unzip(_ ipa: URL, to dir: URL) throws {
        try FileManager.default.unzipItem(at: ipa, to: dir)
    }

    private static func zip(_ payloadParent: URL, to ipa: URL) throws {
        // payloadParent 是包含 Payload/ 的目录
        try FileManager.default.zipItem(at: payloadParent, to: ipa, compressionMethod: .deflate)
    }
}
