//  AUML/Sources/App/CertificateImportView.swift
//  证书签名需要用户选 .p12 + .mobileprovision（+ 可选密码）。
//  选完拷进沙箱持久化，存到 LaunchFlow，签名时用 SigningCredential.certificate(...) 构造。

import SwiftUI
import UniformTypeIdentifiers

struct CertificateImportView: View {
    @ObservedObject var flow: LaunchFlow
    @Environment(\.dismiss) private var dismiss

    @State private var pickingP12 = false
    @State private var pickingProvision = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        pickingP12 = true
                    } label: {
                        HStack {
                            Image(systemName: "key.fill")
                            Text(flow.p12URL?.lastPathComponent ?? L("sign.cert.importP12"))
                            Spacer()
                            if flow.p12URL != nil { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                        }
                    }

                    SecureField(L("sign.cert.password"), text: $flow.certPassword)
                        .textContentType(.password)

                    Button {
                        pickingProvision = true
                    } label: {
                        HStack {
                            Image(systemName: "doc.text.fill")
                            Text(flow.provisionURL?.lastPathComponent ?? L("sign.cert.importProvision"))
                            Spacer()
                            if flow.provisionURL != nil { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                        }
                    }
                } header: {
                    Text(L("sign.method.certificate"))
                } footer: {
                    Text(L("sign.cert.hint"))
                }
            }
            .navigationTitle(L("sign.method.certificate"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L("common.ok")) { dismiss() }
                }
            }
            // asCopy 文件选择器：iPad 上文件能选、不灰
            .sheet(isPresented: $pickingP12) {
                DocumentPicker(onPick: { url in
                    do {
                        let saved = try FileImportStore.persist(url, as: "certificate.\(FileImportStore.ext(url))")
                        flow.p12URL = saved
                        flow.appendLog("✓ p12: \(saved.lastPathComponent)")
                    } catch {
                        flow.appendLog("✗ p12: \(error.localizedDescription)")
                    }
                }, onComplete: { pickingP12 = false })
            }
            .sheet(isPresented: $pickingProvision) {
                DocumentPicker(onPick: { url in
                    do {
                        let saved = try FileImportStore.persist(url, as: "profile.\(FileImportStore.ext(url))")
                        flow.provisionURL = saved
                        flow.appendLog("✓ provision: \(saved.lastPathComponent)")
                    } catch {
                        flow.appendLog("✗ provision: \(error.localizedDescription)")
                    }
                }, onComplete: { pickingProvision = false })
            }
        }
    }
}
