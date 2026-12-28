//  NebulaLauncher/Sources/App/DownloadHubView.swift
//  下载中心：保留原有「选版本下载 / 导入 IPA」能力，并为后续 AU 模组商店预留入口。
//  所有动作只改 LaunchFlow 状态并触发 MainView 挂的 sheet，核心逻辑零改动。

import SwiftUI

struct DownloadHubView: View {
    @ObservedObject var flow: LaunchFlow

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                sourceCard
                downloadCard
                storeTeaser
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L("download.title")).font(.title2.weight(.black)).foregroundStyle(AUTheme.text)
            Text(L("download.sub")).font(.caption).foregroundStyle(AUTheme.textSub)
        }
    }

    // IPA 来源切换：下载 / 本地导入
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

    // 下载动作卡
    private var downloadCard: some View {
        AUCard {
            VStack(alignment: .leading, spacing: 10) {
                cardTitle(icon: "arrow.down.circle", title: L("download.action"))
                Text(L("download.hint"))
                    .font(.caption).foregroundStyle(AUTheme.textSub)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    if flow.source == .download {
                        flow.showVersionPicker = true
                    } else {
                        flow.showIPAImport = true
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: flow.source == .download ? "tag" : "folder")
                        Text(flow.source == .download ? L("version.pick") : L("install.importIPA"))
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AUTheme.accentGrad))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // 模组下载（预留：等资源服务器搭好后接真实下载）
    private var storeTeaser: some View {
        AUCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    cardTitle(icon: "bag.fill", title: L("store.title"))
                    Spacer()
                    AUPill(L("store.soon"), color: AUTheme.warn)
                }
                HStack(spacing: 12) {
                    Image(systemName: "puzzlepiece.extension")
                        .font(.system(size: 34))
                        .foregroundStyle(AUTheme.accentGrad)
                        .frame(width: 52)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("store.coming")).font(.subheadline.weight(.semibold)).foregroundStyle(AUTheme.text)
                        Text(L("store.desc"))
                            .font(.caption).foregroundStyle(AUTheme.textSub)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                AUStatusRow(icon: "cloud.fill",
                            title: L("server.title"),
                            value: ResourceServer.displayAddress,
                            ready: ResourceServer.isConfigured)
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
