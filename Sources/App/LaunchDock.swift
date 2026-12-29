//  AUML/Sources/App/LaunchDock.swift
//  底部固定启动栏 —— Starlight 风格：启动按钮常驻屏幕最下方（TabBar 上方）。
//  挂在当前视图 safeAreaInset(.bottom)，三个 Tab 都能看到，随时一键启动。

import SwiftUI

struct LaunchDock: View {
    @ObservedObject var flow: LaunchFlow
    @EnvironmentObject var lang: LanguageManager

    var body: some View {
        VStack(spacing: 0) {
            AUTheme.lineGrad.frame(height: 2)

            VStack(spacing: 9) {
                if case .failed(let msg) = flow.stage {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text(msg).font(.caption).lineLimit(1)
                        Spacer()
                    }
                    .foregroundStyle(AUTheme.danger)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AUTheme.danger.opacity(0.12)))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(AUTheme.danger.opacity(0.3), lineWidth: 1))
                }

                Button {
                    Task { await flow.runFullFlow() }
                } label: {
                    HStack(spacing: 13) {
                        ZStack {
                            if flow.stage.isBusy {
                                ProgressView().tint(.white)
                            } else {
                                Image(systemName: flow.stage == .readyToLaunch ? "play.fill" : "bolt.fill")
                                    .font(.title2.weight(.bold))
                                    .shadow(color: .white.opacity(0.35), radius: 6)
                            }
                        }
                        .frame(width: 32)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(flow.stage.isBusy ? L("main.status.busy") :
                                 (flow.stage == .readyToLaunch ? L("common.launch") : L("home.start")))
                                .font(.headline.weight(.bold))
                            Text(flow.stage.isBusy ? currentStageText : L("home.start.sub"))
                                .font(.caption).opacity(0.85)
                                .lineLimit(1)
                        }
                        Spacer()
                        if !flow.stage.isBusy {
                            Image(systemName: "arrow.right").font(.body.weight(.bold))
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 15)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(AUTheme.accentGrad)
                            .shadow(color: AUTheme.accent.opacity(0.55), radius: 18, y: 7)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.white.opacity(0.24), lineWidth: 1)
                    )
                    .overlay(
                        LinearGradient(colors: [Color.white.opacity(0.16), Color.white.opacity(0.0)],
                                       startPoint: .top, endPoint: .bottom)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .allowsHitTesting(false)
                    )
                }
                .buttonStyle(.plain)
                .disabled(flow.stage.isBusy)
            }
            .padding(.horizontal, 18)
            .padding(.top, 11)
            .padding(.bottom, 10)
        }
        .background(AUTheme.bgBottom.opacity(0.82))
        .background(.ultraThinMaterial)
    }

    private var currentStageText: String {
        switch flow.stage {
        case .downloading: return L("install.downloading")
        case .decrypting: return L("install.decrypting")
        case .injecting: return L("install.injecting")
        case .signing: return L("sign.stage.signing")
        case .installing: return L("install.installing")
        case .launchingAU: return L("jit.launchingAU")
        case .enablingJIT: return L("jit.enabling")
        case .launching: return L("common.launch")
        default: return ""
        }
    }
}
