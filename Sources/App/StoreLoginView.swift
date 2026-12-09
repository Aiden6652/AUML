//  AUML/Sources/App/StoreLoginView.swift
//  App Store 下载账号登录（与 SideSign 开发者签名登录分开）。
//  用于"选版本下载"：iTunes Store 的下载请求需要独立 store 会话。

import SwiftUI

struct StoreLoginView: View {
    @EnvironmentObject var store: StoreAccount
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var needCode = false
    @State private var busy = false
    @State private var message = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("下载已购版本需要单独登录 App Store 账号（和签名用的账号可以是同一个，但要再登录一次）。")
                        .font(.caption).foregroundStyle(.secondary)
                }

                if needCode {
                    Section {
                        Text("请输入 6 位验证码（受信任设备或短信）")
                        TextField("验证码", text: $code).keyboardType(.numberPad)
                            .textContentType(.oneTimeCode)
                        Button("确认验证码") { submitCode() }.buttonStyle(.borderedProminent)
                    } header: { Text("两步验证") }
                } else {
                    Section {
                        TextField("Apple ID", text: $email)
                            .textContentType(.emailAddress).keyboardType(.emailAddress)
                            .autocapitalization(.none).autocorrectionDisabled()
                        SecureField("密码", text: $password).textContentType(.password)
                        Button("登录下载账号") { login() }
                            .buttonStyle(.borderedProminent)
                            .disabled(email.isEmpty || password.isEmpty || busy)
                        if busy { HStack { ProgressView(); Text("登录中…") } }
                    } header: { Text("App Store 账号") }
                }

                if !message.isEmpty {
                    Section { Text(message).foregroundStyle(.red).font(.caption) }
                }

                if !store.log.isEmpty {
                    Section {
                        ForEach(store.log.suffix(12), id: \.self) { line in
                            Text(line).font(.caption2).foregroundStyle(.secondary)
                        }
                    } header: { Text("诊断") }
                }
            }
            .navigationTitle("下载账号")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func login() {
        busy = true; message = ""
        let e = email, p = password
        password = ""
        Task {
            do {
                try await store.signIn(email: e, password: p) { [weak self] in
                    await self?.waitForCode()
                }
                await MainActor.run { self.busy = false; self.dismiss() }
            } catch {
                await MainActor.run { self.busy = false; self.message = error.localizedDescription }
            }
        }
    }

    /// 等 UI 提交验证码（needCode=true 后 submitCode 唤醒）。
    private func waitForCode() async throws -> String {
        await MainActor.run { self.needCode = true }
        return try await withCheckedThrowingContinuation { cont in
            Task { @MainActor in self.codeContinuation = cont }
        }
    }

    @State private var codeContinuation: CheckedContinuation<String, Error>?

    private func submitCode() {
        let c = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !c.isEmpty else { return }
        code = ""; needCode = false
        let cont = codeContinuation
        codeContinuation = nil
        cont?.resume(returning: c)
    }
}
