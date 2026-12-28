//  NebulaLauncher/Sources/App/SetupView.swift
//  配置页：IPA 来源 / 加载器来源 / 资源服务器 / JIT 方式，卡片化，入口清晰。
//  不再签名 IPA：注入加载器后直接安装。

import SwiftUI

struct SetupView: View {
    @ObservedObject var flow: LaunchFlow
    @Environment(\.aumodOpenSettings) private var openSettings

    var body: some View {
        ZStack {
            AUTheme.bgGradient().ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    header
                    sourceCard
                    noSignCard
                    dylibCard
                    serverCard
                    jitCard
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
        }
        .navigationTitle(L("tab.setup"))
        .navigationBarTitleDisplayMode(.large)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(L("setup.hint"))
                .font(.subheadline).foregroundStyle(AUTheme.textSub)
            Spacer()
        }
        .padding(.bottom, 2)
    }

    // MARK: IPA 来源
    private var sourceCard: some View {
        AUCard {
            VStack(alignment: .leading, spacing: 14) {
                cardTitle(icon: "square.and.arrow.down", title: L("source.title"))

                AUSegmented(title: "", selection: $flow.source) { s in L(s.labelKey) }

                if flow.source == .download {
                    AUStatusRow(icon: "person.crop.circle",
                                title: L("auth.title"),
                                value: AppleIDSession.shared.currentSession?.email ?? L("home.notSignedIn"),
                                ready: AppleIDSession.shared.currentSession != nil) {
                        flow.showLogin = true
                    }
                    AUStatusRow(icon: "tag",
                                title: L("version.pick"),
                                value: flow.selectedVersion?.displayTitle ?? L("version.pick"),
                                ready: flow.selectedVersion != nil) {
                        flow.showVersionPicker = true
                    }
                } else {
                    AUStatusRow(icon: "doc.badge.plus",
                                title: L("install.importIPA"),
                                value: flow.importedIPAURL?.lastPathComponent ?? L("install.ipa.hint"),
                                ready: flow.importedIPAURL != nil) {
                        flow.showIPAImport = true
                    }
                }
            }
        }
    }

    // MARK: 不再签名 IPA
    private var noSignCard: some View {
        AUCard {
            VStack(alignment: .leading, spacing: 10) {
                cardTitle(icon: "signature", title: L("sign.disabled"))
                HStack(spacing: 8) {
                    Image(systemName: "info.circle").foregroundStyle(AUTheme.accent2)
                    Text(L("sign.disabled.hint"))
                        .font(.caption).foregroundStyle(AUTheme.textSub)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: JIT
    private var jitCard: some View {
        AUCard {
            VStack(alignment: .leading, spacing: 14) {
                cardTitle(icon: "bolt.shield", title: L("jit.method.title"))

                AUSegmented(title: "", selection: $flow.jitMethod) { m in jitLabel(m) }

                if flow.jitMethod == .builtInStikJIT {
                    AUStatusRow(icon: "doc.badge.gearshape",
                                title: L("jit.pairing.import"),
                                value: flow.pairingFileURL?.lastPathComponent ?? L("jit.pairing.missing"),
                                ready: flow.pairingFileURL != nil) {
                        flow.showPairingImport = true
                    }
                } else {
                    Text(L("jit.wait.hint"))
                        .font(.caption).foregroundStyle(AUTheme.textSub)
                }
            }
        }
    }

    private func jitLabel(_ m: JITMethod) -> String {
        switch m {
        case .builtInStikJIT: return L("jit.method.builtin.short")
        case .waitForDebugger: return L("jit.method.wait.short")
        }
    }

    // MARK: Loader（服务器拉取 / 本地上传）
    private var dylibCard: some View {
        AUCard {
            VStack(alignment: .leading, spacing: 14) {
                cardTitle(icon: "puzzlepiece.extension", title: L("install.importDylib"))
                AUSegmented(title: L("loader.source"), selection: $flow.loaderSource) { s in L(s.labelKey) }
                if flow.loaderSource == .server {
                    AUStatusRow(icon: "cloud.fill",
                                title: L("server.title"),
                                value: ResourceServer.displayAddress,
                                ready: ResourceServer.isConfigured) {
                        openSettings.wrappedValue = true
                    }
                    Text("\(L("server.loaderName")): \(ResourceServer.loaderFileName)")
                        .font(.caption).foregroundStyle(AUTheme.textSub)
                } else {
                    AUStatusRow(icon: "puzzlepiece.extension",
                                title: L("install.importDylib"),
                                value: flow.loaderDylibURL?.lastPathComponent ?? L("install.dylib.hint"),
                                ready: flow.loaderDylibURL != nil) {
                        flow.showLoaderImport = true
                    }
                }
            }
        }
    }

    // MARK: 资源服务器（IPA / loader / 模组下载共用）
    private var serverCard: some View {
        AUCard {
            VStack(alignment: .leading, spacing: 10) {
                cardTitle(icon: "cloud.fill", title: L("server.section"))
                AUStatusRow(icon: "server.rack",
                            title: L("server.baseURL"),
                            value: ResourceServer.displayAddress,
                            ready: ResourceServer.isConfigured) {
                    openSettings.wrappedValue = true
                }
                Text(L("store.serverHint"))
                    .font(.caption).foregroundStyle(AUTheme.textSub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func cardTitle(icon: String, title: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundStyle(AUTheme.accent2)
            Text(title).font(.headline).foregroundStyle(AUTheme.text)
        }
    }
}
