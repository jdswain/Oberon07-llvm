// FolderAccessButton — small chrome button presenting the system
// folder picker so the user can grant Oed (or any OberonTUI host
// app) access to a folder in iCloud Drive, "On My iPad", or a
// third-party provider. All bookkeeping (security scope, bookmark
// persistence, Env wiring) lives in FolderAccess; this view is just
// the touch affordance plus visible failure feedback — drop it into
// an overlay or toolbar.
//
// Presents via FolderPicker (a UIDocumentPickerViewController
// wrapper), not SwiftUI's .fileImporter — see FolderPicker.swift for
// why. A failed grant shows an alert rather than silently doing
// nothing: the previous version's total silence on failure is what
// made an earlier "sandbox_extension_consume failed" bug invisible
// short of reading the system log.

import SwiftUI

public struct FolderAccessButton: View {
    @State private var isPresented = false
    @State private var folderName: String?
    @State private var failureMessage: String?

    public init() {}

    public var body: some View {
        Button {
            isPresented = true
        } label: {
            Image(systemName: "folder")
                .padding(8)
                .background(.ultraThinMaterial, in: Circle())
        }
        .sheet(isPresented: $isPresented) {
            FolderPicker(
                onPick: { url in
                    if FolderAccess.adopt(url) != nil {
                        folderName = FolderAccess.currentFolderName
                    } else {
                        failureMessage =
                            "Couldn't get access to that folder. Try again, " +
                            "or pick a different one."
                    }
                },
                onCancel: {}
            )
            .ignoresSafeArea()
        }
        .alert("Folder Access Failed", isPresented: .constant(failureMessage != nil), presenting: failureMessage) { _ in
            Button("OK") { failureMessage = nil }
        } message: { message in
            Text(message)
        }
        .accessibilityLabel(folderName.map { "Folder: \($0)" } ?? "Choose Folder")
        .onAppear { folderName = FolderAccess.currentFolderName }
    }
}
