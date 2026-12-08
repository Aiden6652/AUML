//  AUML/Sources/App/AppleIDLoginView.swift
//  Apple ID 登录 sheet。签名与「选版本下载」共用 AppleIDSession.shared 的登录态。
//  密码只在提交瞬间进内存，不落盘、不进日志。

import SwiftUI

struct AppleIDLoginView: View {
    @ObservedObject var session: AppleIDSession
    @Environment(\.dismiss) private var dismiss

    @State private var email = ""
    @State private var password = ""
    @State private var code = ""

    var body: some View {
        NavigationStack {
            Form {
                switch session.stage {
                case .awaiting2FA(let challenge):
                    Section {
                        Text(challengeText(challenge))
                        TextField(L("sign.twofa.placeholder"), text: $code)
                            .keyboardType(.numberPad)
                            .textContentType(.oneTimeCode)
                        Button(L("sign.twofa.confirm")) { session.submit2FA(code); code = "" }
                            .buttonStyle(.borderedProminent)
                        Button(L("common.cancel"), role: .cancel) { session.cancel2FA() }
                    } header: {
                        Text(L("sign.stage.2fa"))
                    }

                case .signingIn:
                    Section {
                        HStack { ProgressView(); Text(L("sign.stage.auth")) }
                    }

                case .signedIn(let who):
                    Section {
                        Label(who, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        Button(L("common.ok")) { dismiss() }
                    }

                default:
                    Section {
                        // Apple ID 登录后端 core（ipadn AppleAuth）尚未接入：
                        // 明确告知状态，不让用户白输密码。签名/下载可改用证书方式或导入本地 IPA。
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "info.circle.fill").foregroundStyle(.orange)
                            Text(L("auth.notIntegrated"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        TextField("Apple ID", text: $email)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .autocapitalization(.none)
                            .autocorrectionDisabled()
                        SecureField(L("auth.password"), text: $password)
                            .textContentType(.password)
                        Button(L("auth.signin")) {
                            guard !email.isEmpty, !password.isEmpty else { return }
                            let e = email, p = password
                            password = ""
                            Task { await session.signIn(email: e, password: p) }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(email.isEmpty || password.isEmpty)
                    } header: {
                        Text(L("auth.title"))
                    } footer: {
                        Text(L("auth.privacy"))
                    }
                }

                if case .failed(let msg) = session.stage {
                    Section { Text(msg).foregroundStyle(.red) }
                }
            }
            .navigationTitle(L("auth.title"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L("common.ok")) { dismiss() }
                }
            }
        }
    }

    private func challengeText(_ ch: TwoFactorChallenge) -> String {
        switch ch {
        case .code: return L("sign.twofa.hint")
        case .sms(let phone): return L("sign.twofa.sms") + (phone.map { " \($0)" } ?? "")
        }
    }
}
