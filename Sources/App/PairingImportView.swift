//  AUML/Sources/App/PairingImportView.swift
//  StikDebug 内置的关键：只需要一个配对文件。
//  导入后拷进 App Documents/StikJIT/pairingFile.plist，JITEnabler 直接读它。

import SwiftUI
import UniformTypeIdentifiers

struct PairingImportView: View {
    @ObservedObject var flow: LaunchFlow
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        picking = true
                    } label: {
                        HStack {
                            Image(systemName: "doc.badge.gearshape")
                            Text(flow.pairingFileURL?.lastPathComponent ?? L("jit.pairing.import"))
                            Spacer()
                            if flow.pairingFileURL != nil {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            }
                        }
                    }
                } header: {
                    Text(L("jit.pairing.title"))
                } footer: {
                    Text(L("jit.pairing.hint"))
                }

                Section {
                    Text(L("jit.pairing.step1"))
                    Text(L("jit.pairing.step2"))
                    Text(L("jit.pairing.step3"))
                } header: {
                    Text(L("jit.pairing.guide"))
                }
            }
            .navigationTitle(L("jit.pairing.import"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L("common.ok")) { dismiss() }
                }
            }
            .sheet(isPresented: $picking) {
                DocumentPicker(onPick: { url in
                    // asCopy:true 给的是普通 URL（已复制进沙箱），无需安全作用域访问
                    do {
                        try PairingStore.importPairing(from: url)
                        flow.pairingFileURL = PairingStore.pairingURL(in: PairingStore.documents())
                        flow.appendLog(L("jit.pairing.ok"))
                    } catch {
                        flow.appendLog("✗ \(L("jit.pairing.fail")): \(error.localizedDescription)")
                    }
                }, onComplete: { picking = false })
            }
        }
    }
}

public enum PairingStore {
    public static func documents() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    public static func pairingURL(in documents: URL) -> URL {
        documents.appendingPathComponent("StikJIT", isDirectory: true)
                 .appendingPathComponent("pairingFile.plist")
    }

    /// 已导入则返回 URL，否则 nil（供原生安装/JIT 共用同一份 RPPairing）。
    public static func pairingURLInDocuments() -> URL? {
        let url = pairingURL(in: documents())
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    public static func importPairing(from src: URL) throws {
        let dir = documents().appendingPathComponent("StikJIT", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dst = pairingURL(in: documents())
        try? FileManager.default.removeItem(at: dst)
        try FileManager.default.copyItem(at: src, to: dst)
    }
}
