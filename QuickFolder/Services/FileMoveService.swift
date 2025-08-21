import Foundation
import AppKit

enum MoveResult {
    case success(newURL: URL)
    case failure(error: Error)
    case collision(existingURL: URL)
}

enum CollisionResolution {
    case replace
    case keepBoth
    case cancel
}

class FileMoveService: ObservableObject {
    static let shared = FileMoveService()
    
    private init() {}
    
    /// Move a file to a destination folder with collision handling
    func moveFile(
        from sourceURL: URL,
        to destinationFolderURL: URL,
        resolution: CollisionResolution = .keepBoth,
        completion: @escaping (MoveResult) -> Void
    ) {
        // Perf: end-to-end move signpost
        let spid = PerfMarks.begin("FileMoveE2E")
        let t0 = DispatchTime.now()
        DispatchQueue.global(qos: .userInitiated).async {
            let result = self.performMove(
                from: sourceURL,
                to: destinationFolderURL,
                resolution: resolution
            )
            
            DispatchQueue.main.async {
                PerfMarks.end(spid, "FileMoveE2E")
                let ms = Double(DispatchTime.now().uptimeNanoseconds - t0.uptimeNanoseconds) / 1_000_000.0
                PerfMarks.info("PERF FileMoveMs: \(Int(ms.rounded()))")
                completion(result)
            }
        }
    }
    
    /// Move multiple files to a destination folder
    func moveFiles(
        from sourceURLs: [URL],
        to destinationFolderURL: URL,
        completion: @escaping ([URL: MoveResult]) -> Void
    ) {
        DispatchQueue.global(qos: .userInitiated).async {
            var results: [URL: MoveResult] = [:]
            
            for sourceURL in sourceURLs {
                let result = self.performMove(
                    from: sourceURL,
                    to: destinationFolderURL,
                    resolution: .keepBoth // Default to keep both for batch operations
                )
                results[sourceURL] = result
            }
            
            DispatchQueue.main.async {
                completion(results)
            }
        }
    }
    
    /// Check if moving would cause a collision
    func checkForCollision(fileName: String, in destinationFolderURL: URL) -> Bool {
        let destinationURL = destinationFolderURL.appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: destinationURL.path)
    }
    
    /// Generate a unique filename by appending a number
    func generateUniqueFileName(for fileName: String, in destinationFolderURL: URL) -> String {
        let fileExtension = (fileName as NSString).pathExtension
        let baseName = (fileName as NSString).deletingPathExtension
        
        var counter = 1
        var uniqueName = fileName
        
        while checkForCollision(fileName: uniqueName, in: destinationFolderURL) {
            if fileExtension.isEmpty {
                uniqueName = "\(baseName) (\(counter))"
            } else {
                uniqueName = "\(baseName) (\(counter)).\(fileExtension)"
            }
            counter += 1
        }
        
        return uniqueName
    }
    
    private func performMove(
        from sourceURL: URL,
        to destinationFolderURL: URL,
        resolution: CollisionResolution
    ) -> MoveResult {
        let fileName = sourceURL.lastPathComponent
        var destinationURL = destinationFolderURL.appendingPathComponent(fileName)
        
        // Check for collision
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            switch resolution {
            case .cancel:
                return .collision(existingURL: destinationURL)
            case .replace:
                // Remove existing file
                do {
                    try FileManager.default.removeItem(at: destinationURL)
                } catch {
                    return .failure(error: error)
                }
            case .keepBoth:
                // Generate unique name
                let uniqueName = generateUniqueFileName(for: fileName, in: destinationFolderURL)
                destinationURL = destinationFolderURL.appendingPathComponent(uniqueName)
            }
        }
        
        // Perform the move using NSFileCoordinator for safety
        var coordinatorError: NSError?
        var moveError: Error?
        var finalURL: URL?
        
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(
            writingItemAt: sourceURL,
            options: .forMoving,
            writingItemAt: destinationURL,
            options: .forReplacing,
            error: &coordinatorError
        ) { (writingSourceURL, writingDestinationURL) in
            do {
                // File operations closure
                let performFS: () throws -> Void = {
                    // Check if it's a cross-volume move (requires copy + delete)
                    let sourceValues = try writingSourceURL.resourceValues(forKeys: [.volumeURLKey])
                    let destValues = try writingDestinationURL.resourceValues(forKeys: [.volumeURLKey])
                    let sourceVolumeURL = sourceValues.volume
                    let destVolumeURL = destValues.volume
                    
                    if sourceVolumeURL == destVolumeURL {
                        // Same volume - use move
                        try FileManager.default.moveItem(at: writingSourceURL, to: writingDestinationURL)
                    } else {
                        // Cross-volume - copy then delete
                        try FileManager.default.copyItem(at: writingSourceURL, to: writingDestinationURL)
                        try FileManager.default.removeItem(at: writingSourceURL)
                    }
                }
                
                // Best-effort: attempt to open security scope on given URLs
                let srcAccessed = writingSourceURL.startAccessingSecurityScopedResource()
                let dstAccessed = writingDestinationURL.startAccessingSecurityScopedResource()
                defer {
                    if srcAccessed { writingSourceURL.stopAccessingSecurityScopedResource() }
                    if dstAccessed { writingDestinationURL.stopAccessingSecurityScopedResource() }
                }
                
                try performFS()
                finalURL = writingDestinationURL
            } catch {
                moveError = error
            }
        }
        
        if let error = coordinatorError ?? moveError {
            return .failure(error: error)
        }
        
        guard let newURL = finalURL else {
            return .failure(error: NSError(domain: "FileMoveService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Unknown error during move"]))
        }
        
        return .success(newURL: newURL)
    }
    
    /// Move file to Trash using NSWorkspace
    func moveToTrash(_ urls: [URL], completion: @escaping (Bool) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            var success = true
            
            for url in urls {
                do {
                    var trashedURL: NSURL?
                    _ = try FileManager.default.trashItem(at: url, resultingItemURL: &trashedURL)
                } catch {
                    AppLog.error("Failed to trash \(url.path): \(error.localizedDescription)")
                    success = false
                }
            }
            
            DispatchQueue.main.async {
                completion(success)
            }
        }
    }
    
    /// Update QuickItem bookmark after successful move
    func updateItemBookmark(_ item: inout QuickItem, newURL: URL) -> Bool {
        guard let newBookmark = BookmarkStore.shared.createBookmark(for: newURL) else {
            return false
        }
        
        item.bookmarkData = newBookmark
        item.lastResolvedURL = newURL
        item.displayName = newURL.lastPathComponent
        item.bookmarkHash = QuickItem.generateUniqueID(for: newURL, bookmarkData: newBookmark)
        
        return true
    }
}

// MARK: - Collision Resolution Alert

extension FileMoveService {
    /// Show collision resolution alert
    static func showCollisionAlert(
        fileName: String,
        completion: @escaping (CollisionResolution) -> Void
    ) {
        let alert = NSAlert()
        alert.messageText = "File Already Exists"
        alert.informativeText = "A file named \"\(fileName)\" already exists in the destination folder."
        
        alert.addButton(withTitle: "Replace")
        alert.addButton(withTitle: "Keep Both")
        alert.addButton(withTitle: "Cancel")
        
        alert.alertStyle = .warning
        
        let response = alert.runModal()
        
        switch response {
        case .alertFirstButtonReturn:
            completion(.replace)
        case .alertSecondButtonReturn:
            completion(.keepBoth)
        default:
            completion(.cancel)
        }
    }
}