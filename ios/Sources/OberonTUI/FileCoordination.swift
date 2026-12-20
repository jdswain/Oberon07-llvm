// FileCoordination.swift — iCloud Drive materialization for the
// Files runtime.
//
// FolderAccess grants a security scope on a whole folder, which is
// enough for Files.OpenDir/NextEntry (metadata-only — directory
// listings work immediately, even for not-yet-downloaded iCloud
// items). But Files.Old/Register touch file *content* via plain
// POSIX fopen/fread/fwrite (Files_rt.c) — that's only reliable once
// the OS has actually materialized the file locally. iCloud Drive is
// backed by Apple's FileProvider mechanism even though it *looks*
// like an ordinary directory under
// /private/var/mobile/Library/Mobile Documents/...; a cloud-only
// placeholder there can make a bare fopen() fail deep in the OS
// (observed as "sandbox_extension_consume failed: 22") because the
// per-item extension a FileProvider hands out for content access is
// separate from the folder-level one FolderAccess already holds.
//
// The fix is NSFileCoordinator: entering its accessor block
// guarantees the OS has downloaded (or is willing to serve) the item
// at that moment, so Files_rt.c's ordinary fopen/fread immediately
// after is then safe. Best-effort by design — these never report
// failure on their own; a file that's genuinely inaccessible still
// fails at the fopen/fread Files_rt.c already does right after, so
// this can only help, never introduce a new failure mode for local
// (non-iCloud) files, which pass through cheaply (coordinating a
// plain local file is a fast no-op download-wise).
//
// Blocking: NSFileCoordinator.coordinate blocks the calling thread
// until the item is downloaded, which — same as Oberon's Files API
// generally — is synchronous by design. A slow iCloud download will
// visibly stall the UI; there's no progress indicator yet.

import Foundation

private func coordinateRead(_ url: URL) {
    try? FileManager.default.startDownloadingUbiquitousItem(at: url)
    let coordinator = NSFileCoordinator()
    var coordError: NSError?
    coordinator.coordinate(readingItemAt: url, options: [], error: &coordError) { _ in
        // Entering here is the guarantee we need; Files_rt.c does its
        // own fopen/fread against `path` right after this returns.
    }
}

private func coordinateWrite(_ url: URL) {
    let coordinator = NSFileCoordinator()
    var coordError: NSError?
    coordinator.coordinate(writingItemAt: url, options: [], error: &coordError) { _ in
        // Same guarantee, for the write side — resolves any pending
        // download/lock before Files_rt.c's fopen(path, "wb").
    }
}

@_cdecl("ios_coordinate_read")
public func ios_coordinate_read(_ pathPtr: UnsafePointer<CChar>?) {
    guard let pathPtr else { return }
    coordinateRead(URL(fileURLWithPath: String(cString: pathPtr)))
}

@_cdecl("ios_coordinate_write")
public func ios_coordinate_write(_ pathPtr: UnsafePointer<CChar>?) {
    guard let pathPtr else { return }
    coordinateWrite(URL(fileURLWithPath: String(cString: pathPtr)))
}
