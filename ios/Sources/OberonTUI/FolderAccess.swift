// FolderAccess — user-directed folder grant for the Files runtime.
//
// iOS apps are sandboxed; there is no ambient "pick any file" access.
// The system document picker (FolderPicker.swift) is the sanctioned
// way to let the user grant a folder outside the sandbox — including
// anywhere under iCloud Drive, "On My iPad/iPhone", or a third-party
// provider (Dropbox, Google Drive, ...). Once granted, the returned
// URL is security-scoped: reads/writes anywhere under it work with
// plain POSIX calls (fopen/opendir) as long as
// startAccessingSecurityScopedResource() stays active — which is
// exactly what the existing Files_rt.c sidecar already does (see
// oc/runtime/ios/Files_rt.c), so no runtime-layer changes are needed
// at all.
//
// A security-scoped bookmark persists the grant across launches so
// the user only has to pick once; restoreIfAvailable() re-resolves
// it at startup, before the Oberon side boots.
//
// Deliberately doesn't stop a previously-granted folder's security
// scope when a new one is adopted: buffers opened from it may still
// be open (and unsaved) in this session, and the scope is bounded to
// the process lifetime either way, so there's nothing to leak across
// launches — only the latest bookmark is persisted.
//
// A bookmark can go bad between launches — most commonly in
// development, where each rebuild re-signs the app and can
// invalidate a sandbox extension token minted for the previous
// signature. Resolving or re-consuming such a bookmark fails (logged
// by the OS as "sandbox_extension_consume failed: 22 (Invalid
// argument)"), and unlike a fresh grant gone wrong, there's no UI to
// show the failure against — restoreIfAvailable runs at launch,
// before any view exists. Left alone, a bad persisted bookmark would
// silently fail the same way on *every* future launch. So on any
// failure here, restoreIfAvailable clears the stored bookmark rather
// than leaving it to rot — the caller falls back to
// Env.useDocumentsDirectory() for this launch, and the folder button
// is fully usable again to grant a fresh (valid) one.

import Foundation
import os

@MainActor
public enum FolderAccess {
    private static let bookmarkKey = "OedFolderBookmark"
    private static let log = Logger(subsystem: "com.oneav.oberon.tui", category: "FolderAccess")

    /// Currently-scoped folder, if any.
    public private(set) static var currentURL: URL?

    /// Display name for chrome (e.g. a folder button's label/tooltip).
    public static var currentFolderName: String? {
        currentURL?.lastPathComponent
    }

    /// Adopt a freshly-picked folder (e.g. a FolderPicker result):
    /// starts its security scope, persists a bookmark so
    /// `restoreIfAvailable()` can re-open it on a later launch, and
    /// points Env's cwd at it (POSIX chdir included, matching
    /// `Env.useDocumentsDirectory()` so Files_rt.c's relative-path
    /// calls resolve here). Returns the folder's path on success, nil
    /// if the OS wouldn't grant a security scope for this URL.
    @discardableResult
    public static func adopt(_ url: URL) -> String? {
        guard url.startAccessingSecurityScopedResource() else {
            log.error("startAccessingSecurityScopedResource failed for freshly-picked \(url.path, privacy: .public)")
            return nil
        }
        currentURL = url
        persistBookmark(for: url)
        applyToEnv(url)
        log.info("adopted folder: \(url.path, privacy: .public)")
        return url.path
    }

    /// Resolve a previously-persisted bookmark and re-open its
    /// security scope. Call once at launch, before the Oberon side
    /// boots. Returns the restored path, or nil if no folder has been
    /// granted yet, or the stored bookmark could no longer be
    /// resolved/consumed (cleared in that case — see header) —
    /// callers should fall back to `Env.useDocumentsDirectory()`
    /// either way.
    @discardableResult
    public static func restoreIfAvailable() -> String? {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return nil }

        var stale = false
        let url: URL
        do {
            url = try URL(resolvingBookmarkData: data, options: [],
                          relativeTo: nil, bookmarkDataIsStale: &stale)
        } catch {
            log.error("bookmark resolve failed (\(error.localizedDescription, privacy: .public)) — clearing stored bookmark")
            UserDefaults.standard.removeObject(forKey: bookmarkKey)
            return nil
        }

        guard url.startAccessingSecurityScopedResource() else {
            log.error("startAccessingSecurityScopedResource failed for restored \(url.path, privacy: .public) — clearing stored bookmark")
            UserDefaults.standard.removeObject(forKey: bookmarkKey)
            return nil
        }

        currentURL = url
        if stale { persistBookmark(for: url) }
        applyToEnv(url)
        log.info("restored folder: \(url.path, privacy: .public)")
        return url.path
    }

    private static func persistBookmark(for url: URL) {
        do {
            let data = try url.bookmarkData()
            UserDefaults.standard.set(data, forKey: bookmarkKey)
        } catch {
            log.error("bookmarkData creation failed for \(url.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func applyToEnv(_ url: URL) {
        Env.setCwd(url.path)
        _ = url.path.withCString { chdir($0) }
    }
}
