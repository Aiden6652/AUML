//  NebulaLauncher/Sources/App/MainView.swift
//  主界面：横竖屏自适应。竖屏单列，横屏左右两栏（左控制/右日志）。
//  三步流程 + 每个前置条件的导入入口 + 日志 + 设置。

import SwiftUI

struct MainView: View {
    @ObservedObject var flow: LaunchFlow
    @EnvironmentObject var lang: LanguageManager
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
        GeometryReader { geo in
            let wide = geo.size.width > 780   // 横屏 / iPad
            Group {
                if wide {
                    HStack(alignment: .top, spacing: 16) {
                        controlPane
                            .frame(width: min(420, geo.size.width * 0.42))
                        logPane
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .padding()
                } else {
                    ScrollView {
                        VStack(spacing: 16) {
                            controlPane
                            logPane
                        }
                        .padding()
                    }
                }
            }
        }
        .navigationTitle(L("main.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape")
                }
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
        } // NavigationStack
    }

    // MARK: - 左/上：控制区

    private var controlPane: some View {
        ScrollView {
            VStack(spacing: 16) {
                // 品牌
                VStack(spacing: 6) {
                    Image(uiImage: UIImage(named: "AppIcon") ?? UIImage())
                        .resizable()
                        .frame(width: 60, height: 60)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    Text(L("app.name")).font(.title2.weight(.bold))
                    Text(L("app.tagline")).font(.caption).foregroundStyle(.secondary)
                }

                // 三步指示
                HStack(spacing: 6) {
                    StepChip(title: L("main.step1"), active: flow.stage == .downloading || flow.stage == .injecting)
                    StepChip(title: L("main.step2"), active: flow.stage == .enablingJIT)
                    StepChip(title: L("main.step3"), active: flow.stage == .readyToLaunch)
                }
                .font(.caption)

                // 配置卡
                VStack(alignment: .leading, spacing: 12) {
                    Picker(L("source.title"), selection: $flow.source) {
                        ForEach(LaunchFlow.IPASource.allCases) { s in
                            Text(L(s.labelKey)).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)

                    if flow.source == .download {
                        Button {
                            if AppleIDSession.shared.currentSession == nil { flow.showLogin = true }
                            else { flow.showVersionPicker = true }
                        } label: {
                            HStack {
                                Image(systemName: "person.circle")
                                Text(AppleIDSession.shared.currentSession?.email ?? L("auth.signin"))
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                            .font(.subheadline)
                        }
                        Button {
                            flow.showVersionPicker = true
                        } label: {
                            HStack {
                                Image(systemName: "tag")
                                Text(flow.selectedVersion?.displayTitle ?? L("version.pick"))
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                            .font(.subheadline)
                        }
                    } else {
                        Button {
                            flow.showIPAImport = true
                        } label: {
                            HStack {
                                Image(systemName: "doc.badge.plus")
                                Text(flow.importedIPAURL?.lastPathComponent ?? L("install.importIPA"))
                                Spacer()
                            }
                            .font(.subheadline)
                        }
                    }

                    Divider()

                    Picker(L("sign.method.title"), selection: $flow.signingMethod) {
                        ForEach(LaunchFlow.SigningMethod.allCases) { m in
                            Text(L(m.labelKey)).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    if flow.signingMethod == .certificate {
                        Button { flow.showCertImport = true } label: {
                            HStack {
                                Image(systemName: "key")
                                Text(L("sign.cert.select"))
                                Spacer()
                                if flow.p12URL != nil && flow.provisionURL != nil {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                }
                            }
                            .font(.subheadline)
                        }
                    }

                    Divider()

                    Picker(L("jit.method.title"), selection: $flow.jitMethod) {
                        ForEach(JITMethod.allCases) { m in
                            Text(jitMethodLabel(m)).tag(m)
                        }
                    }
                    if flow.jitMethod == .builtInStikJIT {
                        Button { flow.showPairingImport = true } label: {
                            HStack {
                                Image(systemName: "doc.badge.gearshape")
                                Text(flow.pairingFileURL?.lastPathComponent ?? L("jit.pairing.import"))
                                Spacer()
                                if flow.pairingFileURL != nil {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                }
                            }
                            .font(.subheadline)
                        }
                    }

                    Divider()

                    Button {
                        flow.showLoaderImport = true
                    } label: {
                        HStack {
                            Image(systemName: "puzzlepiece.extension")
                            Text(flow.loaderDylibURL?.lastPathComponent ?? L("install.importDylib"))
                            Spacer()
                            if flow.loaderDylibURL != nil {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            }
                        }
                        .font(.subheadline)
                    }
                }
                .padding()
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 14))

                // 主按钮
                Button {
                    Task { await flow.runFullFlow() }
                } label: {
                    HStack {
                        if flow.stage.isBusy { ProgressView().tint(.white) }
                        Text(flow.stage == .readyToLaunch ? L("common.launch") : L("install.sign"))
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .disabled(flow.stage.isBusy)
            }
        }
    }

    // MARK: - 右/下：日志

    private var logPane: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(L("main.log")).font(.headline)
                Spacer()
                Button(L("main.clearLog")) { flow.clearLog() }
                    .font(.caption)
            }
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(flow.log, id: \.self) { line in
                        Text(line)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func jitMethodLabel(_ m: JITMethod) -> String {
        switch m {
        case .builtInStikJIT:  return L("jit.method.builtin")
        case .waitForDebugger: return L("jit.method.wait")
        }
    }
}

struct StepChip: View {
    let title: String
    let active: Bool
    var body: some View {
        Text(title)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(active ? Color.blue.opacity(0.18) : Color(.tertiarySystemBackground))
            .clipShape(Capsule())
            .foregroundStyle(active ? .blue : .secondary)
    }
}
