import Foundation

enum PinsProvider {
    static func pinURLs() -> [URL] {
        // Adapt to your model: derive URLs from pinned items
        let app = AppConfig.shared
        // Try to resolve from QuickItem bookmarks if that's your model
        let pins: [QuickItem] = app.pinnedShortcuts
        var urls: [URL] = []
        urls.reserveCapacity(pins.count)
        for pin in pins {
            if let url = pin.lastResolvedURL ?? BookmarkStore.shared.resolveBookmark(pin.bookmarkData) {
                urls.append(url)
            }
        }
        return urls
    }
}