import AppKit

@objc final class NSServicesProvider: NSObject {
    static let shared = NSServicesProvider()
    
    @objc func sendToQuickFolder(_ pboard: NSPasteboard,
                                 userData: String,
                                 error: AutoreleasingUnsafeMutablePointer<NSString?>?) {
        PerfHarness.servicesBegin()
        guard let urls = pboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
              !urls.isEmpty else { return }
        let folders = urls.filter { $0.hasDirectoryPath }
        let files = urls.filter { !$0.hasDirectoryPath }
        // 1) Folders → pin idempotently
        if !folders.isEmpty {
            PinService.shared.pinIfNeeded(folders)
            InfoHUDCenter.success("Pinned \(folders.count) folder\(folders.count == 1 ? "" : "s")")
        }
        // 2) Files → destination picker
        if !files.isEmpty {
            DestinationPicker.present(for: files) { dest in
                // Move files via existing service
                let group = DispatchGroup()
                var movedCount = 0
                for file in files {
                    group.enter()
                    FileMoveService.shared.moveFile(from: file, to: dest.folderURL, resolution: .keepBoth) { result in
                        switch result {
                        case .success:
                            movedCount += 1
                        default:
                            break
                        }
                        group.leave()
                    }
                }
                group.notify(queue: .main) {
                    InfoHUDCenter.success("Moved \(movedCount)/\(files.count) to \(dest.name)")
                }
            }
        }
        PerfHarness.servicesEnd()
    }
}

// MARK: - Pin Service (minimal)

final class PinService {
    static let shared = PinService()
    func pinIfNeeded(_ folders: [URL]) {
        let app = AppConfig.shared
        for url in folders {
            guard let bookmark = BookmarkStore.shared.createBookmark(for: url) else { continue }
            let uniqueID = QuickItem.generateUniqueID(for: url, bookmarkData: bookmark)
            if app.pinnedShortcuts.contains(where: { $0.uniqueID == uniqueID }) { continue }
            var item = QuickItem(displayName: url.lastPathComponent, bookmarkData: bookmark, resolvedURL: url)
            // If no explicit tint, mirror from Finder color tag
            let tags = FolderTaggingService.shared.readFinderTags(for: url)
            var appearance = item.tileAppearance ?? TileAppearance()
            let mirrorTint = TintOption.fromFinderTags(tags)
            appearance.tint = mirrorTint
            item.tileAppearance = mirrorTint == .none ? nil : appearance
            
            item.isNewUntil = Date().addingTimeInterval(5) // subtle new badge
            app.pinnedShortcuts.append(item)
            NotificationCenter.default.post(name: .spotlightApplyChange, object: item, userInfo: ["action": "add"]) 
            // Update recent destinations for convenience
            app.addRecentDestination(bookmark: bookmark, name: url.lastPathComponent)
        }
        app.save()
    }
}

// MARK: - Destination Picker (minimal wrapper)

struct Destination {
    let name: String
    let folderURL: URL
}

enum DestinationPicker {
    static func present(for files: [URL], onSelect: @escaping (Destination) -> Void) {
        let app = AppConfig.shared
        // Build a small list: top 6 pinned, then top 6 recents
        var list: [Destination] = []
        let pinned = app.pinnedShortcuts.prefix(6)
        for p in pinned {
            if let url = BookmarkStore.shared.resolveBookmark(p.bookmarkData) {
                list.append(Destination(name: p.effectiveDisplayName, folderURL: url))
            }
        }
        let recents = app.fetchRecentDestinationsSorted().prefix(6)
        for r in recents {
            if let url = BookmarkStore.shared.resolveBookmark(r.folderBookmark) {
                list.append(Destination(name: r.name, folderURL: url))
            }
        }
        // Reasonable fallback
        if list.isEmpty {
            let fallback = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory())
            list.append(Destination(name: "Downloads", folderURL: fallback))
        }
        // Present sheet/panel above main window if possible
        if let main = AppWindowProvider.mainWindow {
            let hosting = NSHostingController(rootView: DestinationPickerView(destinations: list, onSelect: { d in
                main.contentViewController?.dismiss(nil)
                onSelect(d)
            }, onCancel: {
                main.contentViewController?.dismiss(nil)
            }))
            main.contentViewController?.presentAsSheet(hosting)
            NSApp.activate(ignoringOtherApps: true)
        } else {
            let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 360), styleMask: [.titled, .utilityWindow], backing: .buffered, defer: false)
            let host = NSHostingView(rootView: DestinationPickerView(destinations: list, onSelect: { d in
                panel.orderOut(nil)
                onSelect(d)
            }, onCancel: {
                panel.orderOut(nil)
            }))
            panel.contentView = host
            panel.center()
            panel.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}