//  AUML/Sources/App/LaunchDock.swift
//  底部固定启动栏 —— Starlight 风格：启动按钮常驻屏幕最下方（TabBar 上方）。
//  挂在当前视图 safeAreaInset(.bottom)，三个 Tab 都能看到，随时一键启动。

import SwiftUI

struct LaunchDock: View {
    @ObservedObject var flow: LaunchFlow
    @EnvironmentObject var lang: LanguageManager

    var body: some View {
        VStack(spacing: 0) {
            // 顶部霓虹分隔线
            LinearGradient(
                colors: [.clear, AUTheme.accent.opacity(0.7), AUTheme.accent2.opacity(0.7), .clear],
                startPoint: .leading, endPoint: .trailing
            )
            .frame(height: 1.5)

            VStack(spacing: 9) {
                // 失败提示
                if case .failed(let msg) = flow.stage {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text(msg).font(.caption).lineLimit(1)
                        Spacer()
                    }
                    .foregroundStyle(AUTheme.danger)
                }

                // 主启动按钮 —— 占满宽度，藏在最底部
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
                            }
                        }
                        .frame(width: 30)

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
                            .shadow(color: AUTheme.accent.opacity(0.55), radius: 16, y: 6)
                    )
                }
                .buttonStyle(.plain)
                .disabled(flow.stage.isBusy)
            }
            .padding(.horizontal, 18)
            .padding(.top, 11)
            .padding(.bottom, 10)
        }
        .background(AUTheme.bgBottom.opacity(0.97))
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
