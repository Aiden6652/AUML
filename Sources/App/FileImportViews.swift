//  AUML/Sources/App/FileImportViews.swift
//  通用文件导入：loader dylib 与「导入 IPA」模式。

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
                          allowedContentTypes: [UTType(filenameExtension: "dylib") ?? .data],
                          allowsMultipleSelection: false) { result in
                if let url = try? result.get().first { flow.loaderDylibURL = url }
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
                          allowedContentTypes: [UTType(filenameExtension: "ipa") ?? .archive],
                          allowsMultipleSelection: false) { result in
                if let url = try? result.get().first { flow.importedIPAURL = url }
            }
        }
    }
}
