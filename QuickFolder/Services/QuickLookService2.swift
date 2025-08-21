import Foundation
import AppKit
import Quartz

final class QuickLookService2: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = QuickLookService2()
    private var items: [URL] = []
    private var currentIndex: Int = 0
    private var scopeURLs: [URL] = []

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
        }
    }

    deinit { endScopes() }
    private func endScopes() {
        for u in scopeURLs { u.stopAccessingSecurityScopedResource() }
        scopeURLs.removeAll()
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { items.count }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem {
        items[index] as NSURL
    }

    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard event.type == .keyDown else { return false }
        switch event.keyCode {
        case 123: currentIndex = max(0, currentIndex - 1)
        case 124: currentIndex = min(items.count - 1, currentIndex + 1)
        default: return false
        }
        panel.currentPreviewItemIndex = currentIndex
        return true
    }

    func previewPanelWillClose(_ notification: Notification!) {
        endScopes()
    }
}