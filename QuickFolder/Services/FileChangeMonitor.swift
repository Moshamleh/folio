import Foundation
import AppKit

class FileChangeMonitor: ObservableObject {
    static let shared = FileChangeMonitor()
    
    private var refreshTimer: Timer?
    private let refreshInterval: TimeInterval = 30.0 // 30 seconds
    
    private init() {
        setupNotifications()
        startPeriodicRefresh()
    }
    
    deinit {
        stopPeriodicRefresh()
        NotificationCenter.default.removeObserver(self)
    }
    
    private func setupNotifications() {
        // Monitor app becoming active
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidBecomeActive),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )
        
        // Monitor app going to background
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidResignActive),
            name: NSApplication.didResignActiveNotification,
            object: nil
        )
    }
    
    @objc private func appDidBecomeActive() {
        // Immediate refresh when app becomes active
        refreshAllItems()
        startPeriodicRefresh()
    }
    
    @objc private func appDidResignActive() {
        // Stop periodic refresh when app goes to background
        stopPeriodicRefresh()
    }
    
    private func startPeriodicRefresh() {
        stopPeriodicRefresh() // Ensure no duplicate timers
        
        refreshTimer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { _ in
            self.refreshAllItems()
        }
    }
    
    private func stopPeriodicRefresh() {
        refreshTimer?.invalidate()
        refreshTimer = nil
    }
    
    /// Refresh all items in all groups
    private func refreshAllItems() {
        let appConfig = AppConfig.shared
        var hasChanges = false
        
        // Refresh legacy items
        for i in 0..<appConfig.items.count {
            if refreshItem(&appConfig.items[i]) {
                hasChanges = true
            }
        }
        
        // Refresh group items
        for groupIndex in 0..<appConfig.groups.count {
            for itemIndex in 0..<appConfig.groups[groupIndex].items.count {
                if refreshItem(&appConfig.groups[groupIndex].items[itemIndex]) {
                    hasChanges = true
                }
            }
        }
        
        if hasChanges {
            DispatchQueue.main.async {
                appConfig.saveConfiguration()
            }
        }
    }
    
    /// Refresh a single item and return true if changes were made
    @discardableResult
    private func refreshItem(_ item: inout QuickItem) -> Bool {
        var hasChanges = false
        
        // Try to resolve the bookmark
        if let resolvedURL = BookmarkStore.shared.resolveBookmark(item.bookmarkData) {
            // File exists - check if URL or name changed
            if item.lastResolvedURL != resolvedURL {
                item.lastResolvedURL = resolvedURL
                hasChanges = true
            }
            
            let currentName = resolvedURL.lastPathComponent
            if item.displayName != currentName {
                item.displayName = currentName
                hasChanges = true
            }
            
            // File exists and is accessible - no additional state needed
        } else {
            // File is missing or bookmark is stale
            if item.lastResolvedURL != nil {
                item.lastResolvedURL = nil
                hasChanges = true
            }
        }
        
        return hasChanges
    }
    
    /// Manually refresh specific items (called after in-app moves)
    func refreshItems(_ items: [QuickItem]) {
        let appConfig = AppConfig.shared
        var hasChanges = false
        
        for item in items {
            // Find and refresh in legacy items
            if let index = appConfig.items.firstIndex(where: { $0.id == item.id }) {
                if refreshItem(&appConfig.items[index]) {
                    hasChanges = true
                }
            }
            
            // Find and refresh in groups
            for groupIndex in 0..<appConfig.groups.count {
                if let itemIndex = appConfig.groups[groupIndex].items.firstIndex(where: { $0.id == item.id }) {
                    if refreshItem(&appConfig.groups[groupIndex].items[itemIndex]) {
                        hasChanges = true
                    }
                }
            }
        }
        
        if hasChanges {
            DispatchQueue.main.async {
                appConfig.saveConfiguration()
            }
        }
    }
    
    /// Force immediate refresh of all items
    func forceRefresh() {
        refreshAllItems()
    }
}

// MARK: - QuickItem Missing File Extension

extension QuickItem {
    /// Whether this item's file is missing or bookmark is stale
    var isMissing: Bool {
        get {
            // Check if we can resolve the bookmark
            return BookmarkStore.shared.resolveBookmark(bookmarkData) == nil
        }
        set {
            // This is handled by the FileChangeMonitor
            // We don't actually store a missing flag, we determine it dynamically
        }
    }
    
    /// Get the current resolved URL, refreshing if needed
    var currentResolvedURL: URL? {
        if let cached = lastResolvedURL,
           FileManager.default.fileExists(atPath: cached.path) {
            return cached
        }
        
        // Try to resolve bookmark
        let resolved = BookmarkStore.shared.resolveBookmark(bookmarkData)
        
        // Update cache if successful
        if let resolved = resolved {
            var mutableSelf = self
            mutableSelf.lastResolvedURL = resolved
            // Note: This doesn't persist the change, just updates the cache
        }
        
        return resolved
    }
}