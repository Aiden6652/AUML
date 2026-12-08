//  NebulaLauncher/Sources/App/LanguageOnboardingView.swift
//  首次启动语言选择：主动弹出，选完存本地，之后不再出现。Starlight 深色风格。

import SwiftUI

struct LanguageOnboardingView: View {
    @ObservedObject var lang: LanguageManager

    var body: some View {
        ZStack {
            AUTheme.bgGradient().ignoresSafeArea()
            VStack(spacing: 26) {
                Spacer()

                Image(uiImage: UIImage(named: "AppIcon") ?? UIImage())
                    .resizable()
                    .frame(width: 92, height: 92)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(AUTheme.accentGrad, lineWidth: 2))
                    .shadow(color: AUTheme.accent.opacity(0.4), radius: 20, y: 8)

                Text("选择语言 / Select Language / 언어 선택")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(AUTheme.text)
                    .multilineTextAlignment(.center)

                Text("首次启动只需选择一次，之后会自动记住")
                    .font(.subheadline)
                    .foregroundStyle(AUTheme.textSub)
                    .multilineTextAlignment(.center)

                VStack(spacing: 12) {
                    ForEach(AppLanguage.allCases) { option in
                        Button { lang.choose(option) } label: {
                            HStack {
                                Text(option.nativeLabel)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(AUTheme.text)
                                Spacer()
                                if lang.language == option {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(AUTheme.accent2)
                                }
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 15)
                            .background(AUTheme.card)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(lang.language == option ? AUTheme.accent2 : AUTheme.stroke,
                                        lineWidth: lang.language == option ? 2 : 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 32)

                Spacer()
            }
            .padding()
        }
    }
}
