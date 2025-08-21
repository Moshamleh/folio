import Foundation
import AppKit

enum BookmarkHealth {
    case healthy
    case needsRelocation
    case iCloudDownloading
    case missing
}

struct BookmarkHealthInfo {
    let health: BookmarkHealth
    let lastChecked: Date
    let error: Error?
}

class BookmarkHealthMonitor: ObservableObject {
    static let shared = BookmarkHealthMonitor()
    
    @Published private(set) var healthStatus: [UUID: BookmarkHealthInfo] = [:]
    
    private let healthQueue = DispatchQueue(label: "com.grm.quickfolder.health", qos: .utility)
    private let fileManager = FileManager.default
    private var isMonitoring = false
    
    init() {
        setupNotificationObservers()
    }
    
    private func setupNotificationObservers() {
        // Monitor app lifecycle
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.performHealthCheck()
        }
        
        NotificationCenter.default.addObserver(
            forName: NSApplication.didFinishLaunchingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.performHealthCheck()
        }
        
        // Monitor window focus changes
        NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.performHealthCheck()
        }
    }
    
    // MARK: - Public API
    
    func performHealthCheck() {
        guard !isMonitoring else { return }
        isMonitoring = true
        
        let items = AppConfig.shared.items
        
        healthQueue.async { [weak self] in
            defer {
                DispatchQueue.main.async {
                    self?.isMonitoring = false
                }
            }
            
            for item in items {
                self?.checkItemHealth(item)
            }
        }
    }
    
    func getHealth(for itemID: UUID) -> BookmarkHealthInfo? {
        return healthStatus[itemID]
    }
    
    func isHealthy(_ itemID: UUID) -> Bool {
        return healthStatus[itemID]?.health == .healthy
    }
    
    func needsRelocation(_ itemID: UUID) -> Bool {
        return healthStatus[itemID]?.health == .needsRelocation
    }
    
    func isICloudDownloading(_ itemID: UUID) -> Bool {
        return healthStatus[itemID]?.health == .iCloudDownloading
    }
    
    func relocateItem(_ item: QuickItem, completion: @escaping (QuickItem?) -> Void) {
        BookmarkStore.shared.rebindBookmark(for: item) { [weak self] updatedItem in
            guard let updatedItem = updatedItem else {
                completion(nil)
                return
            }
            
            // Update health status after successful relocation
            DispatchQueue.main.async {
                self?.healthStatus[updatedItem.id] = BookmarkHealthInfo(
                    health: .healthy,
                    lastChecked: Date(),
                    error: nil
                )
            }
            
            completion(updatedItem)
        }
    }
    
    func retryICloudDownload(for item: QuickItem) {
        healthQueue.async { [weak self] in
            guard let self = self else { return }
            // Try to trigger download if it's an iCloud placeholder
            if let url = BookmarkStore.shared.resolveBookmark(item.bookmarkData) {
                let started = url.startAccessingSecurityScopedResource()
                defer { if started { url.stopAccessingSecurityScopedResource() } }
                // Attempt to trigger iCloud download; ignore error if not applicable
                try? FileManager.default.startDownloadingUbiquitousItem(at: url)
            }
            self.checkItemHealth(item)
        }
    }
    
    // MARK: - Private Methods
    
    private func checkItemHealth(_ item: QuickItem) {
        let health = determineHealth(for: item)
        
        DispatchQueue.main.async { [weak self] in
            self?.healthStatus[item.id] = BookmarkHealthInfo(
                health: health.health,
                lastChecked: Date(),
                error: health.error
            )
        }
    }
    
    private func determineHealth(for item: QuickItem) -> (health: BookmarkHealth, error: Error?) {
        // Try to resolve the bookmark
        guard let url = BookmarkStore.shared.resolveBookmark(item.bookmarkData) else {
            return (.needsRelocation, BookmarkError.resolutionFailed)
        }
        
        // Check if file exists
        guard fileManager.fileExists(atPath: url.path) else {
            return (.needsRelocation, BookmarkError.fileNotFound)
        }
        
        // Check if it's an iCloud file that's not downloaded
        if isICloudFile(url) && !isICloudFileDownloaded(url) {
            return (.iCloudDownloading, nil)
        }
        
        // Check if file is accessible
        do {
            let resourceValues = try url.resourceValues(forKeys: [.isReadableKey])
            if resourceValues.isReadable == false {
                return (.needsRelocation, BookmarkError.accessDenied)
            }
        } catch {
            return (.needsRelocation, error)
        }
        
        return (.healthy, nil)
    }
    
    private func isICloudFile(_ url: URL) -> Bool {
        do {
            let resourceValues = try url.resourceValues(forKeys: [.isUbiquitousItemKey])
            return resourceValues.isUbiquitousItem == true
        } catch {
            return false
        }
    }
    
    private func isICloudFileDownloaded(_ url: URL) -> Bool {
        do {
            let resourceValues = try url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
            if let status = resourceValues.ubiquitousItemDownloadingStatus {
                return status != URLUbiquitousItemDownloadingStatus.notDownloaded
            }
            return true // If status not available, assume downloaded
        } catch {
            return false
        }
    }
}

// MARK: - Bookmark Errors

enum BookmarkError: LocalizedError {
    case resolutionFailed
    case fileNotFound
    case accessDenied
    case iCloudUnavailable
    
    var errorDescription: String? {
        switch self {
        case .resolutionFailed:
            return "Could not resolve bookmark"
        case .fileNotFound:
            return "File not found"
        case .accessDenied:
            return "Access denied"
        case .iCloudUnavailable:
            return "iCloud file not available"
        }
    }
    
    // Provide string constants to compare ubiquitousItemDownloadingStatus safely
    static let ubiquitousItemDownloadingStatusNotDownloaded = URLUbiquitousItemDownloadingStatus.notDownloaded
    static let ubiquitousItemDownloadingStatusDownloaded = URLUbiquitousItemDownloadingStatus.downloaded
    static let ubiquitousItemDownloadingStatusCurrent = URLUbiquitousItemDownloadingStatus.current
    
    var recoverySuggestion: String? {
        switch self {
        case .resolutionFailed, .fileNotFound:
            return "Try relocating the file"
        case .accessDenied:
            return "Check file permissions"
        case .iCloudUnavailable:
            return "Wait for iCloud download to complete"
        }
    }
}

// MARK: - Health Status Extensions

extension BookmarkHealth {
    var displayName: String {
        switch self {
        case .healthy:
            return "Healthy"
        case .needsRelocation:
            return "Needs Relocation"
        case .iCloudDownloading:
            return "Downloading from iCloud"
        case .missing:
            return "Missing"
        }
    }
    
    var badgeColor: NSColor {
        switch self {
        case .healthy:
            return .systemGreen
        case .needsRelocation:
            return .systemOrange
        case .iCloudDownloading:
            return .systemBlue
        case .missing:
            return .systemRed
        }
    }
    
    var systemImageName: String {
        switch self {
        case .healthy:
            return "checkmark.circle.fill"
        case .needsRelocation:
            return "exclamationmark.triangle.fill"
        case .iCloudDownloading:
            return "icloud.and.arrow.down"
        case .missing:
            return "xmark.circle.fill"
        }
    }
}