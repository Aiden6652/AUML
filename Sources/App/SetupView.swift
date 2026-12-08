//  NebulaLauncher/Sources/App/SetupView.swift
//  配置页：IPA 来源 / 签名方式 / JIT 方式，卡片化，入口清晰。

import SwiftUI

struct SetupView: View {
    @ObservedObject var flow: LaunchFlow

    var body: some View {
        ZStack {
            AUTheme.bgGradient().ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    header
                    sourceCard
                    signingCard
                    jitCard
                    dylibCard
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

    // MARK: 签名
    private var signingCard: some View {
        AUCard {
            VStack(alignment: .leading, spacing: 14) {
                cardTitle(icon: "signature", title: L("sign.method.title"))

                AUSegmented(title: "", selection: $flow.signingMethod) { m in L(m.labelKey) }

                if flow.signingMethod == .appleID {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle").foregroundStyle(AUTheme.accent2)
                        Text(L("sign.apple.hint"))
                            .font(.caption).foregroundStyle(AUTheme.textSub)
                    }
                } else {
                    AUStatusRow(icon: "key.fill",
                                title: L("sign.cert.select"),
                                value: certValue,
                                ready: flow.p12URL != nil && flow.provisionURL != nil) {
                        flow.showCertImport = true
                    }
                }
            }
        }
    }

    private var certValue: String {
        if flow.p12URL != nil && flow.provisionURL != nil { return L("home.ready") }
        if flow.p12URL != nil { return "p12 ✓ · missing .mobileprovision" }
        if flow.provisionURL != nil { return ".mobileprovision ✓ · missing p12" }
        return L("sign.cert.hint")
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

    // MARK: Loader
    private var dylibCard: some View {
        AUCard {
            VStack(alignment: .leading, spacing: 14) {
                cardTitle(icon: "puzzlepiece.extension", title: L("install.importDylib"))
                AUStatusRow(icon: "puzzlepiece.extension",
                            title: L("install.importDylib"),
                            value: flow.loaderDylibURL?.lastPathComponent ?? L("install.dylib.hint"),
                            ready: flow.loaderDylibURL != nil) {
                    flow.showLoaderImport = true
                }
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
