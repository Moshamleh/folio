import Foundation
import AppKit
import Quartz // For QLPreviewPanel and related protocols
import QuickLook
import QuickLookThumbnailing

final class QuickLookService: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = QuickLookService()

    // Backing storage for panel items and security scopes
    private var items: [URL] = []
    private var currentIndex: Int = 0
    private var scopeURLs: [URL] = []

    // MARK: API
    func show(urls: [URL], startAt index: Int = 0, securityScopes: [URL] = []) {
        guard !urls.isEmpty else { return }
        items = urls
        currentIndex = max(0, min(index, urls.count - 1))
        scopeURLs = securityScopes
        for u in scopeURLs { _ = u.startAccessingSecurityScopedResource() }

        if let panel = QLPreviewPanel.shared() {
            panel.dataSource = self
            panel.delegate = self
            panel.makeKeyAndOrderFront(nil)
            panel.reloadData()
            panel.currentPreviewItemIndex = currentIndex
        } else {
            // Fallback: reveal in Finder if Quick Look is not available
            NSWorkspace.shared.selectFile(urls[currentIndex].path, inFileViewerRootedAtPath: "")
        }
    }

    deinit { endScopes() }

    private func endScopes() {
        for u in scopeURLs { u.stopAccessingSecurityScopedResource() }
        scopeURLs.removeAll()
    }

    // MARK: QLPreviewPanelDataSource
    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { items.count }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem {
        items[index] as NSURL
    }

    // MARK: Optional keyboard navigation
    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard event.type == .keyDown else { return false }
        switch event.keyCode {
        case 123: currentIndex = max(0, currentIndex - 1)   // ←
        case 124: currentIndex = min(items.count - 1, currentIndex + 1) // →
        default: return false
        }
        panel.currentPreviewItemIndex = currentIndex
        return true
    }

    func previewPanelWillClose(_ notification: Notification!) {
        endScopes()
    }

    // Legacy helpers kept for compatibility (not used by new router)
    func previewItem(at url: URL) { show(urls: [url], startAt: 0) }
    func previewItems(at urls: [URL], startingAt index: Int = 0) { show(urls: urls, startAt: index) }

    // Thumbnail helpers (existing)
    func generateThumbnail(for url: URL, size: CGSize, completion: @escaping (NSImage?) -> Void) {
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: size,
            scale: NSScreen.main?.backingScaleFactor ?? 2.0,
            representationTypes: .all
        )
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { thumbnail, _ in
            DispatchQueue.main.async {
                if let thumbnail = thumbnail { completion(thumbnail.nsImage) }
                else { completion(NSWorkspace.shared.icon(forFile: url.path)) }
            }
        }
    }

    func getThumbnailForItem(_ item: QuickItem, completion: @escaping (NSImage?) -> Void) {
        ThumbnailCache.shared.getThumbnail(for: item, completion: completion)
    }
}

// MARK: - Centralized open router (internal)
enum FileOpenRouter {
    /// Opens a single file using preference + Option override.
    static func open(_ url: URL, parentBookmarkURL: URL? = nil) {
        let optionDown = NSApp.currentEvent?.modifierFlags.contains(.option) == true
        let preferQuickLook = AppConfig.shared.openInsideFolioQuickLook
        let useQuickLook = optionDown ? !preferQuickLook : preferQuickLook
        if useQuickLook {
            let scopes = parentBookmarkURL.map { [$0] } ?? []
            QuickLookService.shared.show(urls: [url], startAt: 0, securityScopes: scopes)
        } else {
            NSWorkspace.shared.open(url)
        }
    }

    /// Batch open (uses Quick Look carousel or opens all in Finder)
    static func openBatch(_ urls: [URL], parentBookmarkURL: URL? = nil) {
        guard !urls.isEmpty else { return }
        let optionDown = NSApp.currentEvent?.modifierFlags.contains(.option) == true
        let preferQuickLook = AppConfig.shared.openInsideFolioQuickLook
        let useQuickLook = optionDown ? !preferQuickLook : preferQuickLook
        if useQuickLook {
            let scopes = parentBookmarkURL.map { [$0] } ?? []
            QuickLookService.shared.show(urls: urls, startAt: 0, securityScopes: scopes)
        } else {
            urls.forEach { NSWorkspace.shared.open($0) }
        }
    }
}