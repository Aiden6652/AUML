//  AUML/Sources/App/FileImportViews.swift
//  通用文件导入：loader dylib 与「导入 IPA」模式。
//  统一用 .item 类型 + 沙箱持久化，避免文件变灰/选了读不到。

import SwiftUI
import UniformTypeIdentifiers

struct LoaderImportView: View {
    @ObservedObject var flow: LaunchFlow
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { picking = true } label: {
                        HStack {
                            Image(systemName: "puzzlepiece.extension")
                            Text(flow.loaderDylibURL?.lastPathComponent ?? L("install.importDylib"))
                            Spacer()
                            if flow.loaderDylibURL != nil {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            }
                        }
                    }
                } footer: {
                    Text(L("install.dylib.hint"))
                }
            }
            .navigationTitle(L("install.importDylib"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(L("common.ok")) { dismiss() } }
            }
            .fileImporter(isPresented: $picking,
                          allowedContentTypes: FileImportStore.allowedTypes,
                          allowsMultipleSelection: false) { result in
                guard let url = try? result.get().first else { return }
                do {
                    let saved = try FileImportStore.persist(url, as: "loader.\(FileImportStore.ext(url))")
                    flow.loaderDylibURL = saved
                    flow.appendLog("✓ dylib: \(saved.lastPathComponent)")
                } catch {
                    flow.appendLog("✗ dylib: \(error.localizedDescription)")
                }
            }
        }
    }
}

struct IPAImportView: View {
    @ObservedObject var flow: LaunchFlow
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { picking = true } label: {
                        HStack {
                            Image(systemName: "doc.badge.plus")
                            Text(flow.importedIPAURL?.lastPathComponent ?? L("install.importIPA"))
                            Spacer()
                            if flow.importedIPAURL != nil {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            }
                        }
                    }
                } footer: {
                    Text(L("install.ipa.hint"))
                }
            }
            .navigationTitle(L("install.importIPA"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(L("common.ok")) { dismiss() } }
            }
            .fileImporter(isPresented: $picking,
                          allowedContentTypes: FileImportStore.allowedTypes,
                          allowsMultipleSelection: false) { result in
                guard let url = try? result.get().first else { return }
                do {
                    let saved = try FileImportStore.persist(url, as: "input.\(FileImportStore.ext(url))")
                    flow.importedIPAURL = saved
                    flow.appendLog("✓ IPA: \(saved.lastPathComponent)")
                } catch {
                    flow.appendLog("✗ IPA: \(error.localizedDescription)")
                }
            }
        }
    }
}
