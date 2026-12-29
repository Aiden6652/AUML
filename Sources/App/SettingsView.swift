//  NebulaLauncher/Sources/App/SettingsView.swift
//  设置页：语言在里面选（不是按钮三语切换），改完立即生效。Starlight 深色风格。

import SwiftUI
import SideSign

struct SettingsView: View {
    @ObservedObject var lang: LanguageManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AUAmbientBackground()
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
                        NavigationLink {
                            AnisetteServerView()
                        } label: {
                            HStack {
                                Image(systemName: "server.rack").foregroundStyle(AUTheme.accent2)
                                Text(L("anisette.title"))
                                Spacer()
                                Text(AnisetteServerStore.activeAddress)
                                    .font(.caption).foregroundStyle(AUTheme.textSub)
                                    .lineLimit(1)
                            }
                        }
                    } header: {
                        Text(L("anisette.section")).foregroundStyle(AUTheme.textSub)
                    } footer: {
                        Text(L("anisette.footer")).font(.footnote)
                    }

                    Section {
                        NavigationLink {
                            ResourceServerView()
                        } label: {
                            HStack {
                                Image(systemName: "cloud.fill").foregroundStyle(AUTheme.accent2)
                                Text(L("server.title"))
                                Spacer()
                                Text(ResourceServer.displayAddress)
                                    .font(.caption).foregroundStyle(AUTheme.textSub)
                                    .lineLimit(1)
                            }
                        }
                    } header: {
                        Text(L("server.section")).foregroundStyle(AUTheme.textSub)
                    } footer: {
                        Text(L("server.footer")).font(.footnote)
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
                .listRowBackground(Color.clear)
                .tint(AUTheme.accent2)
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
            AUAmbientBackground()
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

/// anisette 服务器选择：内置节点（国内直连优先）+ 自定义地址。
/// 登录报 403/503/-80045 时换节点即可，解决国内公共节点不稳。
struct AnisetteServerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selected = AnisetteServerStore.selected
    @State private var custom = AnisetteServerStore.custom ?? ""
    @State private var testing = false
    @State private var testResult = ""

    var body: some View {
        ZStack {
            AUAmbientBackground()
            List {
                Section {
                    ForEach(AnisetteServerStore.builtin, id: \.self) { addr in
                        Button {
                            selected = addr
                            AnisetteServerStore.selected = addr
                            AnisetteServerStore.custom = nil
                        } label: {
                            HStack {
                                Text(addr).font(.caption).foregroundStyle(AUTheme.text)
                                Spacer()
                                if selected == addr && AnisetteServerStore.custom == nil {
                                    Image(systemName: "checkmark").foregroundStyle(AUTheme.accent2)
                                }
                            }
                        }
                    }
                } header: {
                    Text(L("anisette.builtin")).foregroundStyle(AUTheme.textSub)
                }

                Section {
                    TextField("https://your-anisette-server", text: $custom)
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .autocorrectionDisabled()
                        .foregroundStyle(AUTheme.text)
                    Button {
                        AnisetteServerStore.custom = custom.isEmpty ? nil : custom
                        if !custom.isEmpty { selected = custom }
                    } label: {
                        Text(L("anisette.saveCustom")).foregroundStyle(AUTheme.accent2)
                    }
                } header: {
                    Text(L("anisette.custom")).foregroundStyle(AUTheme.textSub)
                } footer: {
                    Text(L("anisette.custom.footer")).font(.footnote)
                }

                Section {
                    Button {
                        Task { await testServer() }
                    } label: {
                        HStack {
                            if testing { ProgressView() }
                            Text(L("anisette.test")).foregroundStyle(AUTheme.accent2)
                        }
                    }
                    .disabled(testing)
                    if !testResult.isEmpty {
                        Text(testResult).font(.caption).foregroundStyle(AUTheme.textSub)
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle(L("anisette.title"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func testServer() async {
        testing = true
        testResult = L("anisette.testing")
        defer { testing = false }
        guard let url = try? AnisetteServerStore.url() else {
            testResult = L("anisette.test.fail")
            return
        }
        let ok = await AnisetteDataManager.validateServer(url: url, strict: false)
        testResult = ok ? L("anisette.test.ok") : L("anisette.test.fail")
    }
}

/// 资源服务器配置（IPA / loader / 模组下载共用同一基础地址）。
/// 先留占位，用户用自建服务器搭好后填地址即可，路径约定见 ResourceServer.Kind。
struct ResourceServerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var base = ResourceServer.baseURL
    @State private var loaderName = ResourceServer.loaderFileName
    @State private var testing = false
    @State private var testResult = ""

    var body: some View {
        ZStack {
            AUAmbientBackground()
            List {
                Section {
                    TextField("http://192.168.x.x:8080", text: $base)
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .autocorrectionDisabled()
                        .foregroundStyle(AUTheme.text)
                    TextField("libnebula_standard.dylib", text: $loaderName)
                        .autocapitalization(.none)
                        .autocorrectionDisabled()
                        .foregroundStyle(AUTheme.text)
                    Button {
                        ResourceServer.baseURL = base
                        ResourceServer.loaderFileName = loaderName
                        testResult = L("server.saved")
                    } label: {
                        Text(L("server.save")).foregroundStyle(AUTheme.accent2)
                    }
                } header: {
                    Text(L("server.baseURL")).foregroundStyle(AUTheme.textSub)
                } footer: {
                    Text(L("server.hint")).font(.footnote)
                }

                Section {
                    Button {
                        Task { await test() }
                    } label: {
                        HStack {
                            if testing { ProgressView() }
                            Text(L("server.test")).foregroundStyle(AUTheme.accent2)
                        }
                    }
                    .disabled(testing || !ResourceServer.isConfigured)
                    if !testResult.isEmpty {
                        Text(testResult).font(.caption).foregroundStyle(AUTheme.textSub)
                    }
                } header: {
                    Text(L("server.paths")).foregroundStyle(AUTheme.textSub)
                }
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle(L("server.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L("common.ok")) { dismiss() }.foregroundStyle(AUTheme.accent2)
            }
        }
    }

    private func test() async {
        testing = true
        testResult = L("server.testing")
        defer { testing = false }
        let ok = await ResourceServer.probe()
        testResult = ok ? L("server.test.ok") : L("server.test.fail")
    }
}
