//  AUML/Sources/Models/AppModels.swift
//  跨模块共享的数据模型：版本、Apple ID 账号、可本地化的后端错误。

import Foundation

/// 一个可下载的 Among Us 版本（来自 Apple ID 已购记录 / TestFlight 目录）。
/// version 只是展示用；真正下载要用 buildID + metadata（见 TFDownload.run 的 metadata 参数）。
public struct AUVersion: Identifiable, Hashable, Sendable {
    public let id: String          // buildID，唯一
    public let version: String     // 如 "2024.11.1"
    public let buildNumber: String // CFBundleVersion
    public let date: String?       // 上架/构建日期（展示用）
    public let sizeBytes: Int64?
    public let notes: String?      // 更新说明
    public let isDownloaded: Bool
    public let localIPA: URL?      // 已下载时的本地路径

    public init(id: String,
                version: String,
                buildNumber: String = "",
                date: String? = nil,
                sizeBytes: Int64? = nil,
                notes: String? = nil,
                isDownloaded: Bool = false,
                localIPA: URL? = nil) {
        self.id = id
        self.version = version
        self.buildNumber = buildNumber
        self.date = date
        self.sizeBytes = sizeBytes
        self.notes = notes
        self.isDownloaded = isDownloaded
        self.localIPA = localIPA
    }

    public var displayTitle: String {
        buildNumber.isEmpty ? version : "\(version) (\(buildNumber))"
    }
}

/// 后端未接入的细粒度原因。UI 用它给出明确提示，而不是笼统「失败」。
public enum BackendError: LocalizedError {
    case coreNotIntegrated(String)
    case needsLogin
    case invalidCredential(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .coreNotIntegrated(let name):
            return "后端未接入：\(name)。该模块为闭源/重型原生 core，需单独引入后重签 App。"
        case .needsLogin:
            return "请先登录 Apple ID"
        case .invalidCredential(let s):
            return "凭证无效：\(s)"
        case .cancelled:
            return "已取消"
        }
    }

    /// 本地化 key（供 UI 层 L() 使用）
    public var localizationKey: String {
        switch self {
        case .coreNotIntegrated: return "error.coreMissing"
        case .needsLogin:        return "error.needsLogin"
        case .invalidCredential: return "error.invalidCredential"
        case .cancelled:         return "common.cancel"
        }
    }
}
