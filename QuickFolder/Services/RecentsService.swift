import Foundation
import AppKit

final class RecentsService {
    static let shared = RecentsService()
    private init() {}

    func open(_ entry: RecentEntry) {
        _ = withSecurityScope(bookmark: entry.bookmarkData) { url in
            FileOpenRouter.open(url)
            if let b = BookmarkStore.shared.createBookmark(for: url) {
                AppConfig.shared.upsertRecent(url: url, kind: entry.kind, bookmark: b)
            }
        }
    }

    func open(url: URL) {
        FileOpenRouter.open(url)
        let kind: RecentEntry.Kind = url.hasDirectoryPath ? .folder : .file
        if let b = BookmarkStore.shared.createBookmark(for: url) {
            AppConfig.shared.upsertRecent(url: url, kind: kind, bookmark: b)
        }
    }
}