//  NebulaLauncher/Sources/App/MainView.swift
//  主界面：Air(Amethyst) 风格启动器骨架 —— 左图标栏 / 右信息面板 / 底部启动栏 +
//  四个内容页（首页 / 下载 / 配置 / 日志）。竖屏自动切为顶部标签栏单列。
//  所有 sheet 统一挂在这里，子页只负责展示与触发；核心逻辑全部复用 LaunchFlow。

import SwiftUI

struct MainView: View {
    @ObservedObject var flow: LaunchFlow
    @EnvironmentObject var lang: LanguageManager
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var tab: String = "home"
    @State private var showSettings = false

    private let navItems: [LauncherNavItem] = [
        LauncherNavItem(key: "home", icon: "house.fill", title: L("tab.home")),
        LauncherNavItem(key: "download", icon: "square.and.arrow.down.fill", title: L("tab.download")),
        LauncherNavItem(key: "setup", icon: "slider.horizontal.3", title: L("tab.setup")),
        LauncherNavItem(key: "log", icon: "doc.text.magnifyingglass", title: L("main.log")),
    ]

    var body: some View {
        LauncherShell(
            sidebar: {
                LauncherSidebar(selection: $tab, items: navItems) { showSettings = true }
            },
            info: { LauncherInfoPanel(flow: flow) },
            dock: { LaunchDock(flow: flow) }
        ) {
            VStack(spacing: 0) {
                if sizeClass != .regular {
                    LauncherTopTabs(selection: $tab, items: navItems) { showSettings = true }
                }
                currentPage
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView(lang: lang) }
        .sheet(isPresented: $flow.showLogin) { AppleIDLoginView(session: .shared) }
        .sheet(isPresented: $flow.showVersionPicker) {
            VersionPickerView(session: .shared, flow: flow)
        }
        .sheet(isPresented: $flow.showCertImport) { CertificateImportView(flow: flow) }
        .sheet(isPresented: $flow.showPairingImport) { PairingImportView(flow: flow) }
        .sheet(isPresented: $flow.showLoaderImport) { LoaderImportView(flow: flow) }
        .sheet(isPresented: $flow.showIPAImport) { IPAImportView(flow: flow) }
        .environment(\.aumodOpenSettings, Binding(get: { showSettings }, set: { showSettings = $0 }))
    }

    @ViewBuilder
    private var currentPage: some View {
        NavigationStack {
            switch tab {
            case "download": DownloadHubView(flow: flow)
            case "setup": SetupView(flow: flow)
            case "log": LogView(flow: flow)
            default: HomeView(flow: flow)
            }
        }
    }
}

// MARK: - 打开设置的注入通道
private struct OpenSettingsKey: EnvironmentKey {
    static let defaultValue: Binding<Bool> = .constant(false)
}
extension EnvironmentValues {
    var aumodOpenSettings: Binding<Bool> {
        get { self[OpenSettingsKey.self] }
        set { self[OpenSettingsKey.self] = newValue }
    }
}
