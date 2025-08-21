import Foundation
import AppKit
import UniformTypeIdentifiers

class BookmarkStore: ObservableObject {
    static let shared = BookmarkStore()
    
    private init() {}
    
    func createBookmark(for url: URL) -> Data? {
        do {
            let bookmarkData = try url.bookmarkData(
                options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            return bookmarkData
        } catch {
            AppLog.error("Failed to create bookmark for \(url): \(error.localizedDescription)")
            return nil
        }
    }
    
    func resolveBookmark(_ bookmarkData: Data) -> URL? {
        return withSecurityScope(bookmark: bookmarkData) { url in
            return url
        }
    }
    
    // Compares two bookmarks by resolving them and comparing standardized file URLs
    func compare(_ a: Data, with b: Data) -> Bool {
        let ua = resolveBookmark(a)?.standardizedFileURL
        let ub = resolveBookmark(b)?.standardizedFileURL
        return ua == ub
    }
    
    @available(*, deprecated, message: "Use withSecurityScope instead")
    func stopAccessingResource(_ url: URL) {
        url.stopAccessingSecurityScopedResource()
    }
    
    func rebindBookmark(for item: QuickItem, completion: @escaping (QuickItem?) -> Void) {
        let panel = NSOpenPanel()
        panel.title = "Relocate \"\(item.displayName)\""
        panel.message = "Please select the new location for this item"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        
        panel.begin { (response: NSApplication.ModalResponse) in
            guard response == .OK, let url = panel.url else {
                completion(nil)
                return
            }
            self.rebindBookmark(for: item, to: url, completion: completion)
        }
    }

    // Programmatic rebind to a chosen URL (used by ZSRP review sheet)
    func rebindBookmark(for item: QuickItem, to url: URL, completion: @escaping (QuickItem?) -> Void) {
        guard let newBookmarkData = self.createBookmark(for: url) else {
            completion(nil)
            return
        }
        var updatedItem = item
        updatedItem.bookmarkData = newBookmarkData
        updatedItem.lastResolvedURL = url
        updatedItem.displayName = url.lastPathComponent
        updatedItem.updateLastAccessed()
        completion(updatedItem)
    }
    
    func openWithDefaultApp(_ url: URL) {
        FileOpenRouter.open(url)
    }
    
    func revealInFinder(_ url: URL) {
        NSWorkspace.shared.selectFile(url.path, inFileViewerRootedAtPath: "")
    }
    
    func openWithPicker(urls: [URL]) {
        // Present an application chooser, then open the URLs with that app
        let panel = NSOpenPanel()
        panel.title = "Open With…"
        panel.prompt = "Open"
        panel.allowsMultipleSelection = false
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        // Prefer UTType.application where available, otherwise fallback to ".app" extension
        if #available(macOS 11.0, *) {
            panel.allowedContentTypes = [UTType.application]
        } else {
            panel.allowedFileTypes = ["app"]
        }
        
        panel.begin { (response: NSApplication.ModalResponse) in
            guard response == .OK, let appURL = panel.url else { return }
            if #available(macOS 10.15, *) {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = true
                NSWorkspace.shared.open(urls, withApplicationAt: appURL, configuration: config, completionHandler: nil)
            } else {
                let bundleID = Bundle(url: appURL)?.bundleIdentifier
                NSWorkspace.shared.open(urls,
                                        withAppBundleIdentifier: bundleID,
                                        options: [],
                                        additionalEventParamDescriptor: nil,
                                        launchIdentifiers: nil)
            }
        }
    }
    
    func copyPaths(_ urls: [URL]) {
        let pb = NSPasteboard.general
        pb.clearContents()
        let joined = urls.map { $0.path }.joined(separator: "\n")
        pb.setString(joined, forType: .string)
    }
    
    func url(for item: QuickItem) -> URL? {
        if let u = item.lastResolvedURL { return u }
        return resolveBookmark(item.bookmarkData)
    }
}