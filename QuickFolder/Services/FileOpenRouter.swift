import AppKit
import Foundation

enum FileOpenRouter {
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