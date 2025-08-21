import Foundation

/// RAII helper for security-scoped resource access
/// Automatically calls stopAccessingSecurityScopedResource in deinit
class SecurityScope {
    private let url: URL
    private var isAccessing = false
    
    #if DEBUG
    private static var activeSessionCount = 0
    private static let sessionQueue = DispatchQueue(label: "com.grm.quickfolder.security-sessions")
    
    static var activeSessions: Int {
        return sessionQueue.sync { activeSessionCount }
    }
    #endif
    
    init?(url: URL) {
        self.url = url
        self.isAccessing = url.startAccessingSecurityScopedResource()
        
        if self.isAccessing == false {
            AppLog.error("Failed to start accessing security-scoped resource: \(url.path)")
            return nil
        }
        
        #if DEBUG
        Self.sessionQueue.async {
            Self.activeSessionCount += 1
        }
        #endif
    }
    
    deinit {
        if isAccessing {
            url.stopAccessingSecurityScopedResource()
            
            #if DEBUG
            Self.sessionQueue.async {
                Self.activeSessionCount -= 1
            }
            #endif
        }
    }
}

/// Convenience function for executing code with security-scoped access
/// Automatically manages the security scope lifecycle
func withSecurityScope<T>(bookmark: Data, operation: (URL) throws -> T) rethrows -> T? {
    do {
        var isStale = false
        let url = try URL(
            resolvingBookmarkData: bookmark,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
        
        if isStale {
            AppLog.debug("Bookmark is stale for URL: \(url.path)")
        }
        
        // Start security-scoped access and ensure it's stopped when done
        if url.startAccessingSecurityScopedResource() {
            defer { url.stopAccessingSecurityScopedResource() }
            return try operation(url)
        } else {
            AppLog.error("Failed to start accessing security-scoped resource: \(url.path)")
            return nil
        }
        
    } catch {
        AppLog.error("Failed to resolve bookmark: \(error.localizedDescription)")
        return nil
    }
}