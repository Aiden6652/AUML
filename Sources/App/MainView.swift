//  NebulaLauncher/Sources/App/MainView.swift
//  主界面：三步流程 + 日志 + 设置入口。

import SwiftUI

struct MainView: View {
    @ObservedObject var flow: LaunchFlow
    @EnvironmentObject var lang: LanguageManager
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // 顶部品牌
                    VStack(spacing: 6) {
                        Image(uiImage: UIImage(named: "AppIcon") ?? UIImage())
                            .resizable()
                            .frame(width: 72, height: 72)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        Text(L("app.name")).font(.title2.weight(.bold))
                        Text(L("app.tagline")).font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.top, 8)

                    // 三步指示
                    HStack(spacing: 8) {
                        StepChip(title: L("main.step1"), active: flow.stage.isBusy)
                        StepChip(title: L("main.step2"), active: false)
                        StepChip(title: L("main.step3"), active: flow.stage == .readyToLaunch)
                    }
                    .font(.caption)

                    // 签名方式 + JIT 方式
                    VStack(alignment: .leading, spacing: 10) {
                        Picker(L("sign.method.title"), selection: $flow.signingMethod) {
                            ForEach(LaunchFlow.SigningMethod.allCases) { m in
                                Text(L(m.labelKey)).tag(m)
                            }
                        }
                        .pickerStyle(.segmented)

                        Picker(L("jit.method.title"), selection: $flow.jitMethod) {
                            ForEach(JITMethod.allCases) { m in
                                Text(jitMethodLabel(m)).tag(m)
                            }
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
                    .padding(.horizontal)

                    // 日志
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(L("main.log")).font(.headline)
                            Spacer()
                            Button(L("main.clearLog")) { flow.clearLog() }
                                .font(.caption)
                        }
                        ScrollView(.vertical, frame: .fixedSize(false)) {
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
                        .frame(height: 200)
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .padding()
            }
            .navigationTitle(L("main.title"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView(lang: lang)
            }
        }
    }

    private func jitMethodLabel(_ m: JITMethod) -> String {
        switch m {
        case .builtInStikJIT: return L("jit.method.builtin")
        case .stikDebug:      return L("jit.method.stikdebug")
        case .waitForDebugger:return L("jit.method.wait")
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
