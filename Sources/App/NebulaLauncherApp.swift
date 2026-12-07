//  NebulaLauncher/Sources/App/NebulaLauncherApp.swift
//  App 入口：首次启动弹语言引导，选完进主界面。

import SwiftUI

@main
struct NebulaLauncherApp: App {
    @StateObject private var lang = LanguageManager()
    @StateObject private var flow = LaunchFlow()

    var body: some Scene {
        WindowGroup {
            Group {
                if lang.isLanguageChosen {
                    MainView(flow: flow)
                        .environmentObject(lang)
                } else {
                    LanguageOnboardingView(lang: lang)
                }
            }
            // 语言改变时强制重建整棵 view 树，L() 才会用新 bundle
            .id(lang.language.rawValue)
            .onReceive(NotificationCenter.default.publisher(for: .nebulaLanguageChanged)) { _ in
                // 选择后 isLanguageChosen 已翻转，Group 自动切到主界面
            }
        }
    }
}
