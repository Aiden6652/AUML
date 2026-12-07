//  NebulaLauncher/Sources/App/LanguageOnboardingView.swift
//  首次启动语言选择：主动弹出，选完存本地，之后不再出现。

import SwiftUI

struct LanguageOnboardingView: View {
    @ObservedObject var lang: LanguageManager

    var body: some View {
        VStack(spacing: 28) {
            Spacer()

            Image(systemName: "globe")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(
                    LinearGradient(colors: [.purple, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing)
                )

            Text("选择语言 / Select Language / 언어 선택")
                .font(.title2.weight(.semibold))

            Text("首次启动只需选择一次，之后会自动记住")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            VStack(spacing: 12) {
                ForEach(AppLanguage.allCases) { option in
                    Button {
                        lang.choose(option)
                    } label: {
                        HStack {
                            Text(option.nativeLabel)
                                .font(.body.weight(.medium))
                            Spacer()
                            if lang.language == option {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.blue)
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color(.secondarySystemBackground))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(lang.language == option ? Color.blue : Color.clear, lineWidth: 2)
                        )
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
