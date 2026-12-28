//  NebulaLauncher/Sources/App/HomeView.swift
//  首页：Starlight 风格主启动器 —— 品牌头 / 三步进度 / 大启动按钮 / 就绪状态。

import SwiftUI

struct HomeView: View {
    @ObservedObject var flow: LaunchFlow
    @EnvironmentObject var lang: LanguageManager
    @Environment(\.aumodOpenSettings) private var openSettings

    var body: some View {
        ZStack {
            AUTheme.bgGradient().ignoresSafeArea()
            ScrollView {
                VStack(spacing: 20) {
                    brandHeader
                    stepProgress
                    readinessCard
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { openSettings.wrappedValue = true } label: {
                    Image(systemName: "gearshape")
                        .foregroundStyle(AUTheme.textSub)
                }
            }
        }
    }

    // MARK: 品牌头
    private var brandHeader: some View {
        HStack(spacing: 14) {
            Image(uiImage: UIImage(named: "AppIcon") ?? UIImage())
                .resizable()
                .frame(width: 58, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(AUTheme.accentGrad, lineWidth: 2))

            VStack(alignment: .leading, spacing: 3) {
                Text(L("app.name"))
                    .font(.title.weight(.black))
                    .foregroundStyle(AUTheme.text)
                Text(L("app.tagline"))
                    .font(.caption)
                    .foregroundStyle(AUTheme.textSub)
            }
            Spacer()
        }
    }

    // MARK: 三步进度
    private var stepProgress: some View {
        AUCard {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("home.flow"))
                    .font(.headline).foregroundStyle(AUTheme.text)

                HStack(spacing: 0) {
                    stepItem(index: 1, title: L("main.step1"), done: step1Done, active: flow.stage == .downloading || flow.stage == .decrypting || flow.stage == .injecting || flow.stage == .signing || flow.stage == .installing)
                    connector(done: step1Done)
                    stepItem(index: 2, title: L("main.step2"), done: step2Done, active: flow.stage == .enablingJIT)
                    connector(done: step2Done)
                    stepItem(index: 3, title: L("main.step3"), done: step3Done, active: flow.stage == .readyToLaunch || flow.stage == .launching)
                }
            }
        }
    }

    private func stepItem(index: Int, title: String, done: Bool, active: Bool) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(done ? AUTheme.ok : (active ? AUTheme.accent : AUTheme.cardHilite))
                    .frame(width: 30, height: 30)
                if done {
                    Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white)
                } else {
                    Text("\(index)").font(.caption.weight(.bold)).foregroundStyle(active ? .white : AUTheme.textSub)
                }
            }
            Text(title).font(.caption2).foregroundStyle(done || active ? AUTheme.text : AUTheme.textFaint)
                .multilineTextAlignment(.center).frame(width: 84)
        }
    }

    private func connector(done: Bool) -> some View {
        Rectangle().fill(done ? AUTheme.ok.opacity(0.6) : AUTheme.cardHilite)
            .frame(height: 2).frame(maxWidth: .infinity)
            .padding(.bottom, 22)
    }

    private var step1Done: Bool {
        switch flow.stage {
        case .downloading, .decrypting, .injecting, .signing, .installing,
             .launchingAU, .enablingJIT, .readyToLaunch, .launching: return true
        default: return false
        }
    }
    private var step2Done: Bool {
        switch flow.stage {
        case .readyToLaunch, .launching: return true
        default: return false
        }
    }
    private var step3Done: Bool { flow.stage == .launching }

    // MARK: 就绪状态概览
    private var readinessCard: some View {
        AUCard {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("home.readiness"))
                    .font(.headline).foregroundStyle(AUTheme.text)
                    .padding(.bottom, 4)

                AUStatusRow(icon: "square.stack.3d.down.right",
                            title: L("source.title"),
                            value: sourceValue,
                            ready: sourceReady)

                AUStatusRow(icon: "person.crop.circle",
                            title: L("auth.title"),
                            value: AppleIDSession.shared.currentSession?.email ?? L("home.notSignedIn"),
                            ready: AppleIDSession.shared.currentSession != nil) {
                    flow.showLogin = true
                }

                AUStatusRow(icon: "puzzlepiece.extension",
                            title: L("loader.source"),
                            value: loaderValue,
                            ready: loaderReady) {
                    if flow.loaderSource == .server {
                        openSettings.wrappedValue = true
                    } else {
                        flow.showLoaderImport = true
                    }
                }

                AUStatusRow(icon: "doc.badge.gearshape",
                            title: L("jit.pairing.title"),
                            value: flow.pairingFileURL?.lastPathComponent ?? L("home.notImported"),
                            ready: flow.pairingFileURL != nil) {
                    flow.showPairingImport = true
                }
            }
        }
    }

    private var sourceValue: String {
        switch flow.source {
        case .download: return flow.selectedVersion?.displayTitle ?? L("version.pick")
        case .local: return flow.importedIPAURL?.lastPathComponent ?? L("install.importIPA")
        }
    }
    private var sourceReady: Bool {
        switch flow.source {
        case .download: return flow.selectedVersion != nil
        case .local: return flow.importedIPAURL != nil
        }
    }

    private var loaderValue: String {
        switch flow.loaderSource {
        case .server: return ResourceServer.displayAddress
        case .local: return flow.loaderDylibURL?.lastPathComponent ?? L("home.notImported")
        }
    }
    private var loaderReady: Bool {
        switch flow.loaderSource {
        case .server: return ResourceServer.isConfigured
        case .local: return flow.loaderDylibURL != nil
        }
    }
}
