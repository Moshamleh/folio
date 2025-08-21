import AppKit

struct DownloadItem {
    let url: URL
    let displayName: String
    let modifiedAt: Date
    let isHidden: Bool
}

enum DownloadsProvider {
    /// Returns recent items from the user's Downloads folder using a security-scoped bookmark.
    /// If no bookmark is set, returns an empty array.
    static func recent(limit: Int = 5) -> [DownloadItem] {
        guard let bookmark = AppConfig.shared.downloadsBookmark else { return [] }
        guard let items: [DownloadItem] = withSecurityScope(bookmark: bookmark, operation: { downloadsURL in
            guard let urls = try? FileManager.default.contentsOfDirectory(
                at: downloadsURL,
                includingPropertiesForKeys: [.isHiddenKey, .contentModificationDateKey, .localizedNameKey],
                options: [.skipsPackageDescendants, .skipsSubdirectoryDescendants]
            ) else { return [] }
            return urls.compactMap {
                let rv = try? $0.resourceValues(forKeys:[.isHiddenKey, .contentModificationDateKey, .localizedNameKey])
                guard rv?.isHidden != true else { return nil }
                return DownloadItem(
                    url: $0,
                    displayName: rv?.localizedName ?? $0.lastPathComponent,
                    modifiedAt: rv?.contentModificationDate ?? .distantPast,
                    isHidden: rv?.isHidden ?? false
                )
            }
            .sorted { $0.modifiedAt > $1.modifiedAt }
            .prefix(limit).map { $0 }
        }) else { return [] }
        return items
    }
}