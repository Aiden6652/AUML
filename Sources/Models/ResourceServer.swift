//  AUML/Sources/Models/ResourceServer.swift
//  资源服务器配置（可配置占位）：IPA / loader dylib / 模组下载共用同一基础地址。
//  用户自建下载服务器后，只需在设置页填入基础 URL，无需改代码或重编 App。

import Foundation

enum ResourceServer {
    static let baseURLKey = "auml.resource.server.baseURL"
    static let loaderFileNameKey = "auml.resource.server.loaderName"

    /// 服务器基础地址，空串 = 未配置（占位）
    static var baseURL: String {
        get { UserDefaults.standard.string(forKey: baseURLKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: baseURLKey) }
    }

    /// 从服务器拉取的 loader dylib 文件名（默认 NOS 宿主）
    static var loaderFileName: String {
        get {
            let s = UserDefaults.standard.string(forKey: loaderFileNameKey) ?? ""
            return s.isEmpty ? "libnebula_standard.dylib" : s
        }
        set { UserDefaults.standard.set(newValue, forKey: loaderFileNameKey) }
    }

    static var isConfigured: Bool {
        !baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static var displayAddress: String {
        isConfigured ? baseURL.trimmingCharacters(in: .whitespacesAndNewlines) : L("server.notConfigured")
    }

    /// 拼接资源路径；未配置返回 nil
    static func url(for relativePath: String) -> URL? {
        guard isConfigured else { return nil }
        let base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let rel = relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: base + "/" + rel)
    }

    /// 预留的三类资源目录（服务器搭好后按此约定放文件即可）
    enum Kind: String {
        case ipa = "ipa"          // GET /ipa/{version}.ipa
        case loader = "loader"    // GET /loader/libnebula_standard.dylib
        case mods = "mods"        // GET /mods/index.json + /mods/{id}.dll

        var path: String { rawValue }
    }

    /// 从服务器拉取单个资源到沙箱临时目录
    static func fetch(_ kind: Kind, file: String,
                      progress: @escaping (String) -> Void) async throws -> URL {
        guard let url = url(for: "\(kind.path)/\(file)") else {
            throw ResourceServerError.notConfigured
        }
        progress("GET \(kind.path)/\(file)")
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ResourceServerError.httpError((response as? HTTPURLResponse)?.statusCode ?? -1)
        }
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("server-\(UUID().uuidString)-\(file)")
        try data.write(to: out)
        return out
    }

    /// 连通性探测（只查根地址，不下载大文件）
    static func probe() async -> Bool {
        guard let url = url(for: "") else { return false }
        var req = URLRequest(url: url)
        req.httpMethod = "HEAD"
        req.timeoutInterval = 6
        do {
            let (_, response) = try await URLSession.shared.data(for: req)
            return (response as? HTTPURLResponse) != nil
        } catch {
            return false
        }
    }
}

enum ResourceServerError: LocalizedError {
    case notConfigured
    case httpError(Int)

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "资源服务器未配置，请在设置页填写服务器地址"
        case .httpError(let c): return "资源服务器返回 HTTP \(c)"
        }
    }
}
