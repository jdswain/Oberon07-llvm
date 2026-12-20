// FolderPicker — UIKit document picker wrapped for SwiftUI.
//
// Deliberately NOT built on SwiftUI's .fileImporter. That API wraps
// the same UIDocumentPickerViewController, but folder selections
// through it have a well-documented reliability gap: the returned
// URL's security-scope token is inconsistently valid (manifesting as
// `startAccessingSecurityScopedResource()` failing with
// "sandbox_extension_consume failed: 22 (Invalid argument)"), where
// picking a *file* the same way is fine. Driving
// UIDocumentPickerViewController directly and starting the security
// scope inside its delegate callback — the earliest possible
// synchronous moment, before any SwiftUI state-update indirection —
// is the standard, more reliable pattern.

import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct FolderPicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController,
                                context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick, onCancel: onCancel)
    }

    @MainActor
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        let onCancel: () -> Void

        init(onPick: @escaping (URL) -> Void, onCancel: @escaping () -> Void) {
            self.onPick = onPick
            self.onCancel = onCancel
        }

        func documentPicker(_ controller: UIDocumentPickerViewController,
                            didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { onCancel(); return }
            onPick(url)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCancel()
        }
    }
}
