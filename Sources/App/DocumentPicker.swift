//  AUML/Sources/App/DocumentPicker.swift
//  统一文件选择器：UIDocumentPickerViewController(forOpeningContentTypes:asCopy:true)。
//  替代 SwiftUI .fileImporter（默认 asCopy:false + 安全作用域 URL）——
//  iPad 上从 sheet 里弹 fileImporter 时，文件能看见但选不了（变灰/点不动）。
//  asCopy:true 让系统先把文件复制进 App 沙箱，拿到的是普通 URL，直接可用。

import SwiftUI
import UniformTypeIdentifiers

struct DocumentPicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void
    let onComplete: () -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let vc = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        vc.delegate = context.coordinator
        vc.allowsMultipleSelection = false
        vc.modalPresentationStyle = .formSheet
        vc.preferredContentSize = CGSize(width: 700, height: 620)
        return vc
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick, onComplete: onComplete)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        let onComplete: () -> Void

        init(onPick: @escaping (URL) -> Void, onComplete: @escaping () -> Void) {
            self.onPick = onPick
            self.onComplete = onComplete
        }

        func documentPicker(_ controller: UIDocumentPickerViewController,
                            didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { onPick(url) }
            controller.dismiss(animated: true) { [weak self] in self?.onComplete() }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            controller.dismiss(animated: true) { [weak self] in self?.onComplete() }
        }
    }
}
