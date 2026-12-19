import Foundation

enum SyncFolderAccess {
    struct ResolvedFolder {
        var url: URL
        var stopAccessing: () -> Void
        /// Non-nil when the bookmark was stale and a fresh one was written.
        var refreshedBookmark: Data?
    }

    /// Creates a security-scoped bookmark for a user-chosen directory.
    static func bookmark(for folderURL: URL) throws -> Data {
        try folderURL.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    /// Resolves a bookmark and starts security-scoped access. Caller must call `stopAccessing`.
    /// When the bookmark is stale, attempts to mint a fresh one after access starts.
    static func resolve(_ bookmark: Data) throws -> ResolvedFolder {
        var isStale = false
        let url = try URL(
            resolvingBookmarkData: bookmark,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
        guard url.startAccessingSecurityScopedResource() else {
            throw StoreError.sqlite("Couldn't open the sync folder. Choose the folder again in Settings.")
        }
        var refreshed: Data?
        if isStale {
            refreshed = try? Self.bookmark(for: url)
        }
        return ResolvedFolder(
            url: url,
            stopAccessing: { url.stopAccessingSecurityScopedResource() },
            refreshedBookmark: refreshed
        )
    }

    static func displayPath(for folderURL: URL) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = folderURL.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
}
