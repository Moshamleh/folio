import Foundation
import AppKit
import UniformTypeIdentifiers
#if canImport(CryptoKit)
import CryptoKit
#endif

class RulesEngine: ObservableObject {
    static let shared = RulesEngine()
    
    private let fileCoordinator = NSFileCoordinator()
    private var coordinatorError: NSError?

    // Phase 3: background operation queue for moves/bookmark creation
    private let moveQueue: OperationQueue = {
        let q = OperationQueue()
        q.name = "com.grm.quickfolder.rulesengine.moves"
        q.maxConcurrentOperationCount = 3
        q.qualityOfService = .utility
        return q
    }()
    
    private init() {}
    
    func processFile(url: URL, utType: UTType?) {
        // Offload heavy work (moving, bookmarking) to background queue
        moveQueue.addOperation { [weak self] in
            guard let self = self else { return }
            let appConfig = AppConfig.shared
            
            // Check if file is iCloud placeholder
            let isICloudPlaceholder = self.checkIfICloudPlaceholder(url: url)
            
            // Find matching rule (in priority order)
            guard let matchingRule = self.findMatchingRule(url: url, utType: utType, rules: appConfig.rules) else {
                AppLog.debug("No matching rule for file: \(url.lastPathComponent)")
                return
            }
            
            guard matchingRule.enabled else {
                AppLog.debug("Rule '\(matchingRule.name)' is disabled")
                return
            }
            
            // Find target group
            guard let targetGroup = appConfig.groups.first(where: { $0.id == matchingRule.targetGroupID }) else {
                AppLog.debug("Target group not found for rule: \(matchingRule.name)")
                return
            }
            
            // Create stable file identifier for deduplication
            let uniqueID = QuickItem.generateUniqueID(for: url, bookmarkData: nil)
            
            // Check for global duplicates across all groups
            if let existingItem = self.findDuplicateAcrossGroups(uniqueID: uniqueID, groups: appConfig.groups) {
                AppLog.debug("File already exists in group: \(existingItem.displayName)")
                self.showToast("Already added")
                return
            }
            
            // Handle file move if required
            var finalURL = url
            if matchingRule.alsoMove, let moveDestination = self.resolveMoveDestination(rule: matchingRule) {
                if let movedURL = self.moveFile(from: url, to: moveDestination) {
                    finalURL = movedURL
                    AppLog.debug("Moved file to: \(movedURL.path)")
                } else {
                    AppLog.debug("Failed to move file, using original location")
                    self.showToast("Couldn't move file — kept original")
                }
            }
            
            // Create bookmark for the file
            guard let bookmarkData = BookmarkStore.shared.createBookmark(for: finalURL) else {
                AppLog.error("Failed to create bookmark for: \(finalURL.lastPathComponent)")
                return
            }
            
            // Create QuickItem
            let quickItem = QuickItem(
                displayName: finalURL.lastPathComponent,
                bookmarkData: bookmarkData,
                resolvedURL: finalURL
            )
            
            // Add to target group on main (mutating AppConfig)
            DispatchQueue.main.async {
                if appConfig.addItemToGroup(quickItem, groupID: targetGroup.id) {
                    // Show toast notification
                    let sourceFolder = url.deletingLastPathComponent().lastPathComponent
                    self.showToast("Auto-added '\(quickItem.displayName)' to \(targetGroup.name) (from \(sourceFolder))")

                    // Handle iCloud placeholder
                    if isICloudPlaceholder {
                        self.markAsICloudPending(itemID: quickItem.id)
                    }

                    // Preheat thumbnail
                    ThumbnailCache.shared.preheatThumbnails(for: [quickItem])
                } else {
                    AppLog.error("Failed to add item to group")
                }
            }
        }
    }
    
    private func findMatchingRule(url: URL, utType: UTType?, rules: [AutoRule]) -> AutoRule? {
        // Rules are processed in order: Screenshots → Images → PDFs
        for rule in rules {
            if rule.matchType.matches(url: url, utType: utType) {
                return rule
            }
        }
        return nil
    }
    
    // Non-destructive check used by PreferencesView to preview a rule match
    func performDryRun(url: URL, utType: UTType?) -> AutoRule? {
        let rules = AppConfig.shared.rules
        return findMatchingRule(url: url, utType: utType, rules: rules)
    }
    
    private func createFileIdentifier(for url: URL) -> String {
        // Try to get file ID first (most stable)
        if let resourceValues = try? url.resourceValues(forKeys: [.fileResourceIdentifierKey]),
           let fileID = resourceValues.fileResourceIdentifier {
            return "fileid:\(fileID)"
        }
        
        // Fallback to standardized path + size + modification date
        if let resourceValues = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
           let fileSize = resourceValues.fileSize,
           let modDate = resourceValues.contentModificationDate {
            let standardPath = url.standardizedFileURL.path
            let identifier = "\(standardPath):\(fileSize):\(modDate.timeIntervalSince1970)"
            #if canImport(CryptoKit)
            return SHA256.hash(data: identifier.data(using: .utf8) ?? Data())
                .compactMap { String(format: "%02x", $0) }.joined()
            #else
            return String(identifier.hashValue, radix: 16)
            #endif
        }
        
        // Final fallback to path hash
        let pathData = url.standardizedFileURL.path.data(using: .utf8) ?? Data()
        #if canImport(CryptoKit)
        return SHA256.hash(data: pathData)
            .compactMap { String(format: "%02x", $0) }.joined()
        #else
        return String(pathData.hashValue, radix: 16)
        #endif
    }
    
    private func findDuplicateAcrossGroups(uniqueID: String, groups: [Group]) -> QuickItem? {
        for group in groups {
            if let duplicate = group.items.first(where: { $0.uniqueID == uniqueID }) {
                return duplicate
            }
        }
        return nil
    }
    
    private func resolveMoveDestination(rule: AutoRule) -> URL? {
        guard let bookmarkData = rule.moveDestinationBookmark else { return nil }
        return BookmarkStore.shared.resolveBookmark(bookmarkData)
    }
    
    private func moveFile(from sourceURL: URL, to destinationFolder: URL) -> URL? {
        let fileName = sourceURL.lastPathComponent
        let destinationURL = destinationFolder.appendingPathComponent(fileName)
        
        // Check if destination already exists
        var finalDestinationURL = destinationURL
        var counter = 1
        while FileManager.default.fileExists(atPath: finalDestinationURL.path) {
            let nameWithoutExtension = sourceURL.deletingPathExtension().lastPathComponent
            let fileExtension = sourceURL.pathExtension
            let newName = "\(nameWithoutExtension) \(counter).\(fileExtension)"
            finalDestinationURL = destinationFolder.appendingPathComponent(newName)
            counter += 1
        }
        
        // Perform coordinated move
        var success = false
        fileCoordinator.coordinate(
            writingItemAt: sourceURL,
            options: .forMoving,
            writingItemAt: finalDestinationURL,
            options: .forReplacing,
            error: &coordinatorError
        ) { (writingSourceURL, writingDestinationURL) in
            do {
                try FileManager.default.moveItem(at: writingSourceURL, to: writingDestinationURL)
                success = true
            } catch {
                AppLog.error("Move error: \(error.localizedDescription)")
                coordinatorError = error as NSError
            }
        }
        
        return success ? finalDestinationURL : nil
    }
    
    private func checkIfICloudPlaceholder(url: URL) -> Bool {
        // Use keys that exist across SDKs; treat 'notDownloaded' as placeholder
        do {
            // Try older keys first for broader SDK compatibility
            // Keys differ by platform SDK; build the set conditionally
            var keys = Set<URLResourceKey>()
            keys.insert(.isUbiquitousItemKey)
            #if os(macOS)
            keys.insert(.ubiquitousItemIsDownloadingKey)
            keys.insert(.ubiquitousItemDownloadingStatusKey)
            #endif
            let values = try url.resourceValues(forKeys: keys)
            if values.isUbiquitousItem == true {
                if let isDownloading = values.ubiquitousItemIsDownloading, isDownloading { return true }
                if let status = values.ubiquitousItemDownloadingStatus { return status == URLUbiquitousItemDownloadingStatus.notDownloaded }
            }
        } catch {
            return false
        }
        return false
    }
    
    private func markAsICloudPending(itemID: UUID) {
        // Defer to BookmarkHealthMonitor's model; it already exposes isICloudDownloading
        // Trigger a retry loop using the monitor API instead of directly mutating state
        Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { timer in
            if !BookmarkHealthMonitor.shared.isICloudDownloading(itemID) {
                timer.invalidate()
            }
        }
    }
    
    private func showToast(_ message: String) {
        // Post notification for toast display
        NotificationCenter.default.post(
            name: NSNotification.Name("ShowToast"),
            object: nil,
            userInfo: ["message": message]
        )
    }
}