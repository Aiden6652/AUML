//  NebulaLauncher/Sources/App/SettingsView.swift
//  设置页：语言在里面选（不是按钮三语切换），改完立即生效。Starlight 深色风格。

import SwiftUI

struct SettingsView: View {
    @ObservedObject var lang: LanguageManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AUTheme.bgGradient().ignoresSafeArea()
                List {
                    Section {
                        NavigationLink {
                            LanguagePickerView(lang: lang)
                        } label: {
                            HStack {
                                Image(systemName: "globe").foregroundStyle(AUTheme.accent2)
                                Text(L("settings.language"))
                                Spacer()
                                Text(lang.language.nativeLabel).foregroundStyle(AUTheme.textSub)
                            }
                        }
                    } header: {
                        Text(L("settings.general")).foregroundStyle(AUTheme.textSub)
                    }

                    Section {
                        HStack {
                            Image(systemName: "info.circle").foregroundStyle(AUTheme.accent2)
                            Text(L("settings.version"))
                            Spacer()
                            Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                                .foregroundStyle(AUTheme.textSub)
                        }
                        Text(L("settings.about"))
                            .font(.footnote).foregroundStyle(AUTheme.textSub)
                    } header: {
                        Text(L("settings.about")).foregroundStyle(AUTheme.textSub)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle(L("settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L("common.ok")) { dismiss() }.foregroundStyle(AUTheme.accent2)
                }
            }
        }
    }
}

/// 语言选择子页：三个选项，选中即保存并关闭
struct LanguagePickerView: View {
    @ObservedObject var lang: LanguageManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            AUTheme.bgGradient().ignoresSafeArea()
            List(AppLanguage.allCases) { option in
                Button {
                    lang.choose(option)
                    dismiss()
                } label: {
                    HStack {
                        Text(option.nativeLabel).foregroundStyle(AUTheme.text)
                        Spacer()
                        if lang.language == option {
                            Image(systemName: "checkmark").foregroundStyle(AUTheme.accent2)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle(L("settings.language"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
