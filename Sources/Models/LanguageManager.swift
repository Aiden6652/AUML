//  NebulaLauncher/Sources/Models/LanguageManager.swift
//  语言管理：
//   - 首次启动 → 主动弹语言选择页（简中/EN/한국어）
//   - 选完存 UserDefaults，之后不再询问
//   - 设置页里可随时改
//   - 首次之前跟随系统语言做默认高亮（只认 zh/en/ko，其余回退简中）

import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable {
    case chinese = "zh-Hans"
    case english = "en"
    case korean  = "ko"

    var id: String { rawValue }

    /// 用该语言自身显示名字（不依赖当前系统语言）
    var nativeLabel: String {
        switch self {
        case .chinese: return "简体中文"
        case .english: return "English"
        case .korean:  return "한국어"
        }
    }
}

@MainActor
final class LanguageManager: ObservableObject {
    /// 当前语言；未选定时是系统推测值，但 isLanguageChosen=false
    @Published var language: AppLanguage
    /// 是否已经选过（决定要不要弹首次引导）
    @Published var isLanguageChosen: Bool

    private static let langKey = "aumod.app.language"
    private static let chosenKey = "aumod.app.language.chosen"

    init() {
        let chosen = UserDefaults.standard.bool(forKey: Self.chosenKey)
        self.isLanguageChosen = chosen

        if let saved = UserDefaults.standard.string(forKey: Self.langKey),
           let lang = AppLanguage(rawValue: saved) {
            self.language = lang
        } else {
            // 未存过：跟随系统做默认高亮（用户仍需在引导页确认）
            self.language = Self.systemGuess()
        }
        if chosen { Bundle.setLanguage(self.language.rawValue) }
    }

    /// 用户在引导页或设置页选定
    func choose(_ lang: AppLanguage) {
        language = lang
        isLanguageChosen = true
        UserDefaults.standard.set(lang.rawValue, forKey: Self.langKey)
        UserDefaults.standard.set(true, forKey: Self.chosenKey)
        Bundle.setLanguage(lang.rawValue)
        NotificationCenter.default.post(name: .nebulaLanguageChanged, object: nil)
    }

    private static func systemGuess() -> AppLanguage {
        let sys = Locale.preferredLanguages.first ?? "zh-Hans"
        if sys.hasPrefix("zh") { return .chinese }
        if sys.hasPrefix("ko") { return .korean }
        if sys.hasPrefix("en") { return .english }
        return .chinese
    }
}

// MARK: - Bundle 语言切换
extension Notification.Name {
    static let nebulaLanguageChanged = Notification.Name("nebula.languageChanged")
}

extension Bundle {
    private static let langKey = "aumod.app.language"

    static func setLanguage(_ code: String) {
        UserDefaults.standard.set([code], forKey: "AppleLanguages")
        UserDefaults.standard.synchronize()
    }

    /// 取当前 App 语言的 bundle（L() 用它）
    static var localizedBundle: Bundle {
        let code = UserDefaults.standard.string(forKey: langKey) ?? "zh-Hans"
        guard let path = Bundle.main.path(forResource: code, ofType: "lproj"),
              let b = Bundle(path: path) else { return .main }
        return b
    }
}

/// 本地化快捷函数：L("key")
func L(_ key: String) -> String {
    Bundle.localizedBundle.localizedString(forKey: key, value: key, table: nil)
}
