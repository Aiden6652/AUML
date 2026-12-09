//  AUML/Sources/SAP/Internal/SAPShims.swift
//  ipadn SAP 运行时移植所需的唯一 shim：AppText。
//  其余类型（ToolError/HTTPStatusError/LocalResources/StoreProofRecord/
//  StoreProofStore/AccountBackupService）由 Business/ 下的原样移植文件提供。
//
//  AppText.text 在 ipadn 里查本地化表；AUML 的主 UI 用自己的三语，
//  SAP 内部这些只是诊断/错误提示，用系统本地化回退（中文原文）即可。

import Foundation

enum AppText {
    nonisolated(unsafe) static var locale: Locale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
    static func text(_ value: String.LocalizationValue, in locale: Locale? = nil) -> String {
        String(localized: value)
    }
}

// 以下为 ipadn 完整版里的大类型提供最小编译壳：AUML 的下载链不调用它们的功能，
// 但移植进来的文件在编译期需要这些类型存在。
final class NSLockedValue<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func withLock<T>(_ body: (inout Value) -> T) -> T { lock.lock(); defer { lock.unlock() }; return body(&value) }
}

enum StoreRegions {
    static let codes: [String] = "CN HK US JP KR GB TW SG CA AU DE FR IT ES NL SE NO DK FI CH AT BE IE PT BR MX".split(separator: " ").map(String.init)
    static let defaultComparison = ["CN", "HK", "US", "JP", "KR"]
    static let defaultSearchRegions = ["CN", "US", "HK", "TW", "JP", "GB", "SG"]
    static func name(_ code: String, locale: Locale = AppText.locale) -> String { code }
}

enum ManifestBuilder {
    static let defaultLocalHost = "127.0.0.1"
    static func migratedLocalHost(_ value: String) -> String { value }
}

struct AppSearchRanking {
    static func deduplicatePreservingOrder<T: Hashable>(_ items: [T]) -> [T] {
        var seen = Set<T>()
        return items.filter { seen.insert($0).inserted }
    }
}

struct VersionMetadata: Codable, Sendable {
    var version: String = ""
    var build: String = ""
    var released: Date?
    var notes: String?
}

struct ReleaseNote: Codable, Sendable {
    var version: String = ""
    var date: Date?
    var text: String = ""
}
