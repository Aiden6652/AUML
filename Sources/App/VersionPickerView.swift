//  AUML/Sources/App/VersionPickerView.swift
//  版本选择 sheet：列出该 Apple ID 已购/可下载的 AU 版本，用户挑一个下载，
//  而不是写死「下载最新版」。数据来自 AppleIDSession.backend.listVersions。

import SwiftUI

struct VersionPickerView: View {
    @ObservedObject var session: AppleIDSession
    @ObservedObject var flow: LaunchFlow
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = StoreAccount.shared
    @State private var showStoreLogin = false

    var body: some View {
        NavigationStack {
            Group {
                // 下载走独立 iTunes Store 登录（与签名用的开发者登录是两套）
                VStack(spacing: 6) {
                    HStack {
                        Image(systemName: store.isLoggedIn ? "checkmark.circle.fill" : "exclamationmark.circle")
                            .foregroundStyle(store.isLoggedIn ? .green : .orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.isLoggedIn ? "下载账号：\(store.email)" : "下载账号：未登录")
                                .font(.subheadline)
                            Text("下载需单独登录 App Store 账号")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(store.isLoggedIn ? "切换" : "登录") { showStoreLogin = true }
                            .buttonStyle(.bordered)
                    }
                    Divider()
                }
                .padding(.horizontal)

                if session.versions.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "tray")
                            .font(.largeTitle).foregroundStyle(.secondary)
                        Text(L("version.empty")).foregroundStyle(.secondary)
                        Button(L("version.reload")) {
                            Task { await session.loadVersions() }
                        }
                        .buttonStyle(.bordered)
                    }
                } else {
                    List(session.versions) { v in
                        Button {
                            flow.selectedVersion = v
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(v.displayTitle).font(.headline)
                                    if let date = v.date {
                                        Text(date).font(.caption).foregroundStyle(.secondary)
                                    }
                                    if let size = v.sizeBytes, size > 0 {
                                        Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                                            .font(.caption2).foregroundStyle(.tertiary)
                                    }
                                }
                                Spacer()
                                if v.isDownloaded {
                                    Image(systemName: "arrow.down.circle.fill").foregroundStyle(.green)
                                }
                                if flow.selectedVersion?.id == v.id {
                                    Image(systemName: "checkmark").foregroundStyle(.blue)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle(L("version.title"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L("version.reload")) { Task { await session.loadVersions() } }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L("common.ok")) { dismiss() }
                }
            }
            .task {
                if session.versions.isEmpty { await session.loadVersions() }
            }
            .sheet(isPresented: $showStoreLogin) {
                StoreLoginView().environmentObject(store)
            }
        }
    }
}
