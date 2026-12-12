//  AUML/Sources/IPA/NativeInstaller.swift
//  原生安装：把 Rust staticlib (libipadn_native.a, idevice) 通过 dlsym 调起来，
//  经 LocalDevVPN 回环 + 远程配对文件直连本机 installd —— 与电脑装包等价，
//  系统会保留 App Store 购买记录、可原地覆盖、可继续更新。
//
//  移植自 ipadn v2.3.5 (GPL-2.0-or-later)，只搬功能不搬 UI/本地化：
//  - 去掉 AppText / ToolError / InstallLog / LocalResources / ZIPFoundation 依赖
//  - 保留 dlsym FFI、配对文件校验、NWBrowser 端口发现、runBlocking 大栈
//  - 配对文件复用 AUML 已导入的那份（StikJIT 与 NativeInstall 都是 RPPairing 格式）
//  Rust 库未编进包时 isAvailable=false，调用方走 SideStore 引导。
//
//  LICENSE: Rust 侧 idevice 为 MIT（见 Vendor/NativeInstall/LICENSE-idevice.txt），
//  ipadn Swift 壳为 GPL-2.0-or-later，与本文件 GPL-3.0-only 兼容。

import Foundation
import Network
#if canImport(Darwin)
import Darwin
#endif

public enum NativeInstallError: LocalizedError {
    case unavailable
    case unsupportedOS
    case noPairing
    case failure(stage: String, detail: String)

    public var errorDescription: String? {
        switch self {
        case .unavailable:    return "当前包不含原生安装组件，请用 SideStore 安装"
        case .unsupportedOS:  return "原生安装需要 iOS/iPadOS 17.4 及以上"
        case .noPairing:      return "请先导入远程配对文件（RPPairing）"
        case .failure(let s, let d):
            return d.isEmpty ? "原生安装失败（\(s)）" : "原生安装失败（\(s)）：\(String(d.prefix(160)))"
        }
    }
}

public enum NativeInstaller {

    // MARK: - 系统上的已装 App

    public struct InstalledApp: Decodable, Equatable, Sendable {
        public var installed = false
        public var bundleID: String?
        public var name: String?
        public var version: String?
        public var build: String?
        public var signer: String?
        public var placeholder: Bool?
        public var storeItemID: String?
        public var storeVersionID: String?
        public var hasPurchaseRecord: Bool?
        public var manifestInstall: Bool?
        private enum CodingKeys: String, CodingKey {
            case installed, version, build, signer, placeholder, name
            case bundleID = "bundle_id"
            case storeItemID = "store_item_id", storeVersionID = "store_version_id"
            case hasPurchaseRecord = "has_purchase_record", manifestInstall = "manifest_install"
        }
        public var recognisedByAppStore: Bool {
            installed && storeItemID != nil && hasPurchaseRecord == true && manifestInstall != true
        }
    }

    public struct Outcome: Equatable, Sendable {
        public let upgraded: Bool
        public let after: InstalledApp?
    }

    public enum Phase: Equatable, Sendable {
        case connecting
        case uploading(Double)
        case installing(Double)
    }

    // MARK: - FFI（运行时符号解析，库未编进则全 nil）

    private typealias ProgressFunction = @convention(c) (UnsafeMutableRawPointer?, Int32, UInt64, UInt64) -> Void
    private typealias InstallFunction = @convention(c) (UnsafePointer<CChar>, ProgressFunction?, UnsafeMutableRawPointer?) -> UnsafeMutablePointer<CChar>?
    private typealias LookupFunction = @convention(c) (UnsafePointer<CChar>) -> UnsafeMutablePointer<CChar>?
    private typealias CancelFunction = @convention(c) () -> Void
    private typealias FreeFunction = @convention(c) (UnsafeMutablePointer<CChar>?) -> Void

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let handle = dlopen(nil, RTLD_NOW), let pointer = dlsym(handle, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }
    private static let installFunction = symbol("iPadnNativeInstall", as: InstallFunction.self)
    private static let lookupFunction = symbol("iPadnNativeLookup", as: LookupFunction.self)
    private static let cancelFunction = symbol("iPadnNativeCancel", as: CancelFunction.self)
    private static let freeFunction = symbol("iPadnNativeFree", as: FreeFunction.self)

    public static var isAvailable: Bool {
        installFunction != nil && lookupFunction != nil && cancelFunction != nil && freeFunction != nil
    }

    public static var isSystemVersionSupported: Bool {
        if #available(iOS 17.4, *) { return true }
        return false
    }

    // MARK: - 配对文件（复用 AUML 已导入的 StikJIT RPPairing）

    /// 只接受远程配对（RPPairing）：32 字节公钥 + 32 字节私钥 + identifier。
    /// 老式 lockdown 配对（带证书）不能用于原生安装。
    public static func validatePairingFile(_ data: Data) throws {
        guard data.count <= 64 * 1024,
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            throw NativeInstallError.noPairing
        }
        if plist["HostCertificate"] != nil || plist["DeviceCertificate"] != nil {
            throw NativeInstallError.noPairing
        }
        guard (plist["public_key"] as? Data)?.count == 32,
              (plist["private_key"] as? Data)?.count == 32,
              let identifier = plist["identifier"] as? String, !identifier.isEmpty else {
            throw NativeInstallError.noPairing
        }
    }

    // MARK: - 请求 / 回复

    private static let deviceAddress = "10.7.0.1"
    private static let fallbackPort: UInt16 = 49152

    private static func request(bundleID: String, package: URL?, pairingFile: URL, port: UInt16) throws -> String {
        guard isAvailable else { throw NativeInstallError.unavailable }
        guard isSystemVersionSupported else { throw NativeInstallError.unsupportedOS }
        guard FileManager.default.fileExists(atPath: pairingFile.path) else { throw NativeInstallError.noPairing }
        guard !bundleID.isEmpty else { throw NativeInstallError.failure(stage: "request", detail: "bundle id 为空") }
        var body: [String: Any] = [
            "pairing_file": pairingFile.path, "host": deviceAddress,
            "port": Int(port), "bundle_id": bundleID, "hostname": "AUML"
        ]
        if let package { body["ipa"] = package.path }
        return String(decoding: try JSONSerialization.data(withJSONObject: body), as: UTF8.self)
    }

    private struct Reply: Decodable {
        let ok: Bool
        let stage: String?
        let message: String?
        let upgraded: Bool?
        let app: InstalledApp?
        let after: InstalledApp?
    }
    private static func decode(_ pointer: UnsafeMutablePointer<CChar>?) throws -> Reply {
        guard let pointer else { throw NativeInstallError.failure(stage: "reply", detail: "no reply") }
        defer { freeFunction?(pointer) }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: Data(String(cString: pointer).utf8)) else {
            throw NativeInstallError.failure(stage: "reply", detail: "unreadable reply")
        }
        if !reply.ok {
            if reply.stage == "cancelled" { throw CancellationError() }
            throw NativeInstallError.failure(stage: reply.stage ?? "unknown", detail: reply.message ?? "")
        }
        return reply
    }

    // MARK: - 一次一个操作（Rust 侧只有一个 cancel 标志）

    private static let gate = NSLock()
    private static var running = false
    private static var activeToken: UUID?
    private static var cancellingToken: UUID?

    private static func tryAcquireGate() -> UUID? {
        gate.lock(); defer { gate.unlock() }
        guard !running else { return nil }
        let token = UUID()
        running = true; activeToken = token; cancellingToken = nil
        return token
    }
    private static func end(token: UUID) {
        gate.lock(); defer { gate.unlock() }
        guard activeToken == token else { return }
        running = false; activeToken = nil; cancellingToken = nil
    }
    private static func cancelIfActive(_ token: UUID) {
        gate.lock()
        let matches = running && activeToken == token
        if matches { cancellingToken = token }
        gate.unlock()
        if matches { cancelFunction?() }
    }
    public static func cancel() {
        gate.lock()
        let hasActive = running && activeToken != nil
        if hasActive { cancellingToken = activeToken }
        gate.unlock()
        cancelFunction?()
    }

    /// Rust/C 隧道 FFI 阻塞，放到 4MB 大栈的独立线程，避免 Swift 协作线程池栈溢出。
    private static func runBlocking<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            let thread = Thread {
                do { continuation.resume(returning: try work()) }
                catch { continuation.resume(throwing: error) }
            }
            thread.name = "AUML.NativeInstall"
            thread.qualityOfService = .userInitiated
            thread.stackSize = 4 * 1024 * 1024
            thread.start()
        }
    }

    // MARK: - 端口发现（本机 _remotepairing._tcp）

    private static func resolvePort() async -> UInt16 {
        await withCheckedContinuation { (cont: CheckedContinuation<UInt16, Never>) in
            let queue = DispatchQueue(label: "app.auml.remotepairing.port")
            var finished = false
            let browser = NWBrowser(for: .bonjour(type: "_remotepairing._tcp", domain: "local."), using: .tcp)
            func finish(_ port: UInt16?) {
                guard !finished else { return }
                finished = true
                browser.cancel()
                cont.resume(returning: port ?? fallbackPort)
            }
            browser.browseResultsChangedHandler = { results, _ in
                guard let first = results.first, case .service = first.endpoint else { return }
                let connection = NWConnection(to: first.endpoint, using: .tcp)
                connection.stateUpdateHandler = { state in
                    if case .ready = state {
                        if case .hostPort(_, let port) = connection.currentPath?.remoteEndpoint {
                            finish(port.rawValue)
                        }
                        connection.cancel()
                    }
                }
                connection.start(queue: queue)
            }
            browser.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 2.5) { finish(nil) }
        }
    }

    // MARK: - 对外入口

    /// 检查本机安装通道（走一次 lookup，穿透 VPN + 配对 + 隧道）。
    public static func lookup(bundleID: String, pairingFile: URL) async throws -> InstalledApp {
        guard isAvailable else { throw NativeInstallError.unavailable }
        guard isSystemVersionSupported else { throw NativeInstallError.unsupportedOS }
        guard let token = tryAcquireGate() else { throw NativeInstallError.failure(stage: "busy", detail: "另一个安装正在进行") }
        defer { end(token: token) }
        let port = await resolvePort()
        let body = try request(bundleID: bundleID, package: nil, pairingFile: pairingFile, port: port)
        return try await withTaskCancellationHandler {
            try await runBlocking {
                guard let lookupFunction else { throw NativeInstallError.unavailable }
                let reply = try decode(body.withCString { lookupFunction($0) })
                guard let app = reply.app else { throw NativeInstallError.failure(stage: "reply", detail: "missing app") }
                return app
            }
        } onCancel: {
            cancelIfActive(token)
        }
    }

    /// 原生安装已签名 IPA。进度通过 progress 回传（0...1）。
    public static func install(package: URL, bundleID: String, pairingFile: URL,
                               progress: @escaping @Sendable (Phase) -> Void) async throws -> Outcome {
        guard isAvailable else { throw NativeInstallError.unavailable }
        guard isSystemVersionSupported else { throw NativeInstallError.unsupportedOS }
        guard let token = tryAcquireGate() else { throw NativeInstallError.failure(stage: "busy", detail: "另一个安装正在进行") }
        defer { end(token: token) }
        let port = await resolvePort()
        let body = try request(bundleID: bundleID, package: package, pairingFile: pairingFile, port: port)

        return try await withTaskCancellationHandler {
            try await runBlocking {
                guard let installFunction else { throw NativeInstallError.unavailable }
                final class ProgressBox: @unchecked Sendable {
                    let handler: @Sendable (Phase) -> Void
                    init(_ h: @escaping @Sendable (Phase) -> Void) { handler = h }
                }
                let box = Unmanaged.passRetained(ProgressBox(progress))
                defer { box.release() }
                let callback: ProgressFunction = { context, phase, done, total in
                    guard let context else { return }
                    let fraction = total > 0 ? min(1, Double(done) / Double(total)) : 0
                    let handler = Unmanaged<ProgressBox>.fromOpaque(context).takeUnretainedValue().handler
                    switch phase {
                    case 1: handler(.uploading(fraction))
                    case 2: handler(.installing(fraction))
                    default: handler(.connecting)
                    }
                }
                let reply = try decode(body.withCString { installFunction($0, callback, box.toOpaque()) })
                return Outcome(upgraded: reply.upgraded ?? false, after: reply.after)
            }
        } onCancel: {
            cancelIfActive(token)
        }
    }
}
