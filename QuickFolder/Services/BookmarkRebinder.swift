import Foundation
import AppKit
import SwiftUI

final class BookmarkRebinder {
    static let shared = BookmarkRebinder()
    private init() {}
    
    // Cache previously-authorized parent folders to avoid repeated prompts
    private var authorizedParents: Set<String> = []
    
    // Rebind items: create security-scoped bookmarks for portable items
    // append closure decides where each rebound QuickItem lives (group or pinned)
    func rebind(portableItems: [ConfigExport.PortableItem], append: (_ portable: ConfigExport.PortableItem, _ item: QuickItem) -> Void) {
        let fm = FileManager.default
        var rebound = 0
        var skipped = 0
        
        for p in portableItems {
            let path = p.path
            let parent = URL(fileURLWithPath: path).deletingLastPathComponent()
            if !authorizedParents.contains(parent.path) {
                if !fm.fileExists(atPath: parent.path) {
                    // Prompt user to choose parent if missing; allow selecting nearest existing ancestor
                    let panel = NSOpenPanel()
                    panel.title = "Grant Access for \(parent.lastPathComponent)"
                    panel.message = "Select the folder that contains your items so QuickFolder can access them."
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    panel.allowsMultipleSelection = false
                    panel.directoryURL = parent
                    if panel.runModal() == .OK, let chosen = panel.url {
                        authorizedParents.insert(chosen.path)
                    } else {
                        skipped += 1
                        continue
                    }
                } else {
                    // Parent exists; mark as authorized implicitly
                    authorizedParents.insert(parent.path)
                }
            }
            let url = URL(fileURLWithPath: path)
            guard fm.fileExists(atPath: url.path) else { skipped += 1; continue }
            guard let bookmark = BookmarkStore.shared.createBookmark(for: url) else { skipped += 1; continue }
            var qi = QuickItem(displayName: p.displayName, bookmarkData: bookmark, resolvedURL: url, customLabel: p.label)
            qi.isNewUntil = nil
            append(p, qi)
            rebound += 1
        }
        AppConfig.shared.saveConfiguration()
        InfoHUDCenter.success("Rebind complete (\(rebound) updated, \(skipped) skipped)")
    }
}