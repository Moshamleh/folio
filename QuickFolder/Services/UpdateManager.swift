import Foundation

#if canImport(Sparkle)
import Sparkle

class UpdateManager: NSObject, ObservableObject {
    static let shared = UpdateManager()
    
    private var updaterController: SPUStandardUpdaterController?
    @Published var automaticallyChecksForUpdates = true
    @Published var automaticallyDownloadsUpdates = true
    
    override init() {
        super.init()
        setupUpdater()
        loadUpdatePreferences()
    }
    
    private func setupUpdater() {
        // Initialize Sparkle updater
        updaterController = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: self,
            userDriverDelegate: nil
        )
        
        // Configure updater settings
        if let updater = updaterController?.updater {
            updater.automaticallyChecksForUpdates = automaticallyChecksForUpdates
            updater.automaticallyDownloadsUpdates = automaticallyDownloadsUpdates
            
            // Set update check interval (24 hours)
            updater.updateCheckInterval = 24 * 60 * 60
            
            // Privacy-first: no system profiling
            updater.sendsSystemProfile = false
        }
    }
    
    private func loadUpdatePreferences() {
        automaticallyChecksForUpdates = UserDefaults.standard.bool(forKey: "automaticallyChecksForUpdates")
        automaticallyDownloadsUpdates = UserDefaults.standard.bool(forKey: "automaticallyDownloadsUpdates")
        
        // Default to ON for first run
        if !UserDefaults.standard.bool(forKey: "hasSetUpdatePreferences") {
            automaticallyChecksForUpdates = true
            automaticallyDownloadsUpdates = true
            saveUpdatePreferences()
            UserDefaults.standard.set(true, forKey: "hasSetUpdatePreferences")
        }
        
        // Apply settings to updater
        updaterController?.updater.automaticallyChecksForUpdates = automaticallyChecksForUpdates
        updaterController?.updater.automaticallyDownloadsUpdates = automaticallyDownloadsUpdates
    }
    
    func saveUpdatePreferences() {
        UserDefaults.standard.set(automaticallyChecksForUpdates, forKey: "automaticallyChecksForUpdates")
        UserDefaults.standard.set(automaticallyDownloadsUpdates, forKey: "automaticallyDownloadsUpdates")
        
        // Apply to updater immediately
        updaterController?.updater.automaticallyChecksForUpdates = automaticallyChecksForUpdates
        updaterController?.updater.automaticallyDownloadsUpdates = automaticallyDownloadsUpdates
    }
    
    func checkForUpdates() {
        updaterController?.checkForUpdates(nil)
    }
    
    var canCheckForUpdates: Bool {
        return updaterController?.updater.canCheckForUpdates ?? false
    }
}

// MARK: - SPUUpdaterDelegate
extension UpdateManager: SPUUpdaterDelegate {
    func feedURLString(for updater: SPUUpdater) -> String? {
        // Return nil to use SUFeedURL from Info.plist (single source of truth)
        return nil
    }
    
    func updater(_ updater: SPUUpdater, didFinishLoading appcast: SUAppcast) {
        AppLog.info("Appcast loaded successfully")
    }
    
    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        AppLog.info("Update found: \(item.displayVersionString)")
    }
    
    func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        AppLog.info("No updates available")
    }
    
    func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) {
        AppLog.info("Installing update: \(item.displayVersionString)")
    }
    
    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        AppLog.error("Update error: \(error.localizedDescription)")
    }
}

#else

// Fallback stub so the app compiles without Sparkle package installed
class UpdateManager: NSObject, ObservableObject {
    static let shared = UpdateManager()
    
    @Published var automaticallyChecksForUpdates = true
    @Published var automaticallyDownloadsUpdates = true
    
    override init() {
        super.init()
    }
    
    func saveUpdatePreferences() { }
    func checkForUpdates() { }
    var canCheckForUpdates: Bool { false }
}

#endif