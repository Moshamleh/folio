import Foundation

/// Centralized manager for Watch Folders functionality
class WatchFoldersManager: ObservableObject {
    static let shared = WatchFoldersManager()
    
    private let folderWatcher = FolderWatcher.shared
    private let rulesEngine = RulesEngine.shared
    
    private init() {}
    
    func startWatching() {
        let appConfig = AppConfig.shared
        folderWatcher.startWatching(folders: appConfig.watchedFolders)
        AppLog.info("Started watching \(appConfig.watchedFolders.count) folders")
    }
    
    func stopWatching() {
        folderWatcher.stopWatching()
        AppLog.info("Stopped watching all folders")
    }
    
    func restartWatching() {
        stopWatching()
        startWatching()
    }
    
    /// Test method to verify the system works
    func testWatchSystem() {
        let appConfig = AppConfig.shared
        
        AppLog.debug("=== Watch Folders Test ===")
        AppLog.debug("Groups: \(appConfig.groups.count)")
        for group in appConfig.groups {
            AppLog.debug("  - \(group.name): \(group.items.count) items")
        }
        
        AppLog.debug("Watched Folders: \(appConfig.watchedFolders.count)")
        for folder in appConfig.watchedFolders {
            AppLog.debug("  - \(folder.name): active=\(folder.isActive), recursive=\(folder.recursive)")
        }
        
        AppLog.debug("Rules: \(appConfig.rules.count)")
        for rule in appConfig.rules {
            AppLog.debug("  - \(rule.name): enabled=\(rule.enabled), alsoMove=\(rule.alsoMove)")
        }
        
        AppLog.debug("Current Group: \(appConfig.currentGroup?.name ?? "None")")
        AppLog.debug("========================")
    }
}