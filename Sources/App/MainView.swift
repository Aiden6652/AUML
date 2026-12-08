//  NebulaLauncher/Sources/App/MainView.swift
//  主界面：Starlight 风格 —— 底部 Tab（首页 / 配置 / 日志 / 设置）。
//  所有 sheet 统一挂在这里，子页只负责展示与触发。

import SwiftUI

struct MainView: View {
    @ObservedObject var flow: LaunchFlow
    @EnvironmentObject var lang: LanguageManager
    @State private var tab: Tab = .home
    @State private var showSettings = false

    enum Tab { case home, setup, log }

    var body: some View {
        TabView(selection: $tab) {
            HomeView(flow: flow)
                .tabItem { Label(L("tab.home"), systemImage: "house.fill") }
                .tag(Tab.home)

            SetupView(flow: flow)
                .tabItem { Label(L("tab.setup"), systemImage: "slider.horizontal.3") }
                .tag(Tab.setup)

            LogView(flow: flow)
                .tabItem { Label(L("main.log"), systemImage: "doc.text.magnifyingglass") }
                .tag(Tab.log)
        }
        .tint(AUTheme.accent2)
        .background(AUTheme.bgGradient().ignoresSafeArea())
        .sheet(isPresented: $showSettings) { SettingsView(lang: lang) }
        .sheet(isPresented: $flow.showLogin) { AppleIDLoginView(session: .shared) }
        .sheet(isPresented: $flow.showVersionPicker) {
            VersionPickerView(session: .shared, flow: flow)
        }
        .sheet(isPresented: $flow.showCertImport) { CertificateImportView(flow: flow) }
        .sheet(isPresented: $flow.showPairingImport) { PairingImportView(flow: flow) }
        .sheet(isPresented: $flow.showLoaderImport) { LoaderImportView(flow: flow) }
        .sheet(isPresented: $flow.showIPAImport) { IPAImportView(flow: flow) }
        // 让子页能打开设置
        .environment(\.aumodOpenSettings, Binding(get: { showSettings }, set: { showSettings = $0 }))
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
