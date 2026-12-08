//  AUML/Sources/App/FileImportStore.swift
//  统一处理 UIDocumentPicker / fileImporter 的安全作用域 URL：
//  1) allowedContentTypes 用 .item —— 所有文件都可选，避免冷门扩展名（p12/dylib/mobileprovision）变灰。
//  2) 选中后 startAccessingSecurityScopedResource 拿访问权。
//  3) 拷进 App Documents/Imports 持久化，返回沙箱 URL（安全作用域 URL 在回调结束后失效）。

import Foundation
import UniformTypeIdentifiers

public enum FileImportStore {

    /// fileImporter 统一用这个 —— 保证任何文件都能选、按钮能响应。
    public static let allowedTypes: [UTType] = [.item]

    public static func documents() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    /// 把安全作用域 URL 拷进沙箱，返回持久化 URL。
    /// - Parameters:
    ///   - source: fileImporter 回调给的 URL
    ///   - preferredName: 落盘文件名（保留扩展名），如 "cert.p12"
    public static func persist(_ source: URL, as preferredName: String) throws -> URL {
        let dir = documents().appendingPathComponent("Imports", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dst = dir.appendingPathComponent(preferredName)

        let didAccess = source.startAccessingSecurityScopedResource()
        defer { if didAccess { source.stopAccessingSecurityScopedResource() } }

        try? FileManager.default.removeItem(at: dst)
        try FileManager.default.copyItem(at: source, to: dst)
        return dst
    }

    /// 校验扩展名（提示用，不阻断 —— 让 iOS 文件选择器自己决定）。
    public static func ext(_ url: URL) -> String {
        url.pathExtension.lowercased()
    }
}
