import Foundation
import AppKit
import QuickLookThumbnailing
import UniformTypeIdentifiers
#if canImport(CryptoKit)
import CryptoKit
#endif

class ThumbnailCache: ObservableObject {
    static let shared = ThumbnailCache()
    
    private let cacheDirectory: URL
    private let thumbnailSize = CGSize(width: 256, height: 256)
    private let fileManager = FileManager.default
    private let thumbnailGenerator = QLThumbnailGenerator.shared
    private let maxCacheSize: Int64 = 200 * 1024 * 1024 // 200 MB
    
    // In-memory cache for quick access
    private var memoryCache: [String: NSImage] = [:]
    private let memoryCacheQueue = DispatchQueue(label: "com.grm.quickfolder.memory-cache", attributes: .concurrent)
    
    // LRU tracking for disk cache
    private var accessTimes: [String: Date] = [:]
    private let accessQueue = DispatchQueue(label: "com.grm.quickfolder.access-times")
    
    // Background queue for thumbnail generation
    private let thumbnailQueue = DispatchQueue(label: "com.grm.quickfolder.thumbnails", qos: .userInitiated)
    
    // Track ongoing operations to prevent duplicates
    private var ongoingOperations: Set<String> = []
    private let operationsQueue = DispatchQueue(label: "com.grm.quickfolder.operations")
    private var memoryPressureSource: DispatchSourceMemoryPressure?
    
    init() {
        // Create cache directory in ~/Library/Caches/com.grm.quickfolder/thumbnails
        let cachesDirectory = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first!
        cacheDirectory = cachesDirectory
            .appendingPathComponent("com.grm.quickfolder")
            .appendingPathComponent("thumbnails")
        
        createCacheDirectoryIfNeeded()
        setupMemoryWarningObserver()
        
        // Start background cleanup on launch
        DispatchQueue.global(qos: .utility).async {
            self.cleanupCacheIfNeeded()
        }
        
        // Schedule periodic cleanup during idle time
        setupIdleCleanup()
    }
    
    private func createCacheDirectoryIfNeeded() {
        do {
            try fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true, attributes: nil)
        } catch {
            AppLog.error("Failed to create thumbnail cache directory: \(error.localizedDescription)")
        }
    }
    
    private func setupMemoryWarningObserver() {
        // macOS doesn't post didReceiveMemoryWarning. Use DispatchSourceMemoryPressure.
        memoryPressureSource = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        memoryPressureSource?.setEventHandler { [weak self] in
            AppLog.info("Memory pressure detected; clearing thumbnail memory cache")
            self?.clearMemoryCache()
        }
        memoryPressureSource?.resume()
    }
    
    private func setupIdleCleanup() {
        // Schedule cleanup every 30 minutes during idle time
        Timer.scheduledTimer(withTimeInterval: 30 * 60, repeats: true) { [weak self] _ in
            DispatchQueue.global(qos: .utility).async {
                self?.cleanupCacheIfNeeded()
            }
        }
    }
    
    // MARK: - Public API
    
    func getThumbnail(for item: QuickItem, completion: @escaping (NSImage?) -> Void) {
        // Check if item has custom appearance and use custom cache key
        let cacheKey: String
        if let customKey = FolderCustomizationService.shared.generateCustomTileCacheKey(for: item) {
            cacheKey = customKey
        } else {
            cacheKey = generateCacheKey(for: item)
        }
        
        // Check memory cache first
        memoryCacheQueue.async { [weak self] in
            if let cachedImage = self?.memoryCache[cacheKey] {
                DispatchQueue.main.async {
                    completion(cachedImage)
                }
                return
            }
            
            // Check disk cache
            self?.checkDiskCache(for: cacheKey, item: item, completion: completion)
        }
    }
    
    func clearCachedThumbnail(cacheKey: String) {
        memoryCacheQueue.async(flags: .barrier) { [weak self] in
            self?.memoryCache.removeValue(forKey: cacheKey)
        }
        
        thumbnailQueue.async { [weak self] in
            guard let self = self else { return }
            let cacheURL = self.cacheDirectory.appendingPathComponent("\(cacheKey).png")
            try? self.fileManager.removeItem(at: cacheURL)
        }
    }
    
    func preheatThumbnails(for items: [QuickItem]) {
        thumbnailQueue.async { [weak self] in
            for item in items {
                self?.generateThumbnailIfNeeded(for: item) { _ in
                    // Preheat - no completion needed
                }
            }
        }
    }
    
    func clearCache() {
        memoryCacheQueue.async(flags: .barrier) { [weak self] in
            self?.memoryCache.removeAll()
        }
        
        thumbnailQueue.async { [weak self] in
            guard let self = self else { return }
            do {
                let contents = try self.fileManager.contentsOfDirectory(at: self.cacheDirectory, includingPropertiesForKeys: nil)
                for url in contents {
                    try self.fileManager.removeItem(at: url)
                }
            } catch {
                AppLog.error("Failed to clear thumbnail cache: \(error.localizedDescription)")
            }
        }
    }
    
    func clearMemoryCache() {
        memoryCacheQueue.async(flags: .barrier) { [weak self] in
            self?.memoryCache.removeAll()
        }
    }
    
    // MARK: - Private Methods
    
    private func checkDiskCache(for cacheKey: String, item: QuickItem, completion: @escaping (NSImage?) -> Void) {
        let cacheURL = cacheDirectory.appendingPathComponent("\(cacheKey).png")
        
        if fileManager.fileExists(atPath: cacheURL.path) {
            // Load from disk cache
            if let image = NSImage(contentsOf: cacheURL) {
                // Update access time for LRU
                accessQueue.async { [weak self] in
                    self?.accessTimes[cacheKey] = Date()
                }
                
                // Store in memory cache
                memoryCacheQueue.async(flags: .barrier) { [weak self] in
                    self?.memoryCache[cacheKey] = image
                }
                
                DispatchQueue.main.async {
                    completion(image)
                }
                return
            }
        }
        
        // Generate new thumbnail
        generateThumbnailIfNeeded(for: item, completion: completion)
    }
    
    private func generateThumbnailIfNeeded(for item: QuickItem, completion: @escaping (NSImage?) -> Void) {
        // Use custom cache key if item has custom appearance
        let cacheKey: String
        let isCustom: Bool
        if let customKey = FolderCustomizationService.shared.generateCustomTileCacheKey(for: item) {
            cacheKey = customKey
            isCustom = true
        } else {
            cacheKey = generateCacheKey(for: item)
            isCustom = false
        }
        
        // Check if operation is already ongoing
        var alreadyInProgress = false
        operationsQueue.sync {
            if ongoingOperations.contains(cacheKey) {
                alreadyInProgress = true
            } else {
                ongoingOperations.insert(cacheKey)
            }
        }
        guard !alreadyInProgress else {
            DispatchQueue.main.async {
                completion(self.getFallbackIcon(for: item))
            }
            return
        }
        
        thumbnailQueue.async { [weak self] in
            defer {
                if let self = self {
                    let _: Void = self.operationsQueue.sync {
                        self.ongoingOperations.remove(cacheKey)
                    }
                }
            }
            
            guard let self = self,
                  let url = self.resolveURL(for: item) else {
                DispatchQueue.main.async {
                    completion(self?.getFallbackIcon(for: item))
                }
                return
            }
            
            if isCustom {
                self.generateCustomThumbnail(for: item, url: url, cacheKey: cacheKey, completion: completion)
            } else {
                self.generateThumbnail(for: url, cacheKey: cacheKey, completion: completion)
            }
        }
    }
    
    private func generateCustomThumbnail(for item: QuickItem, url: URL, cacheKey: String, completion: @escaping (NSImage?) -> Void) {
        // First generate the base thumbnail
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: thumbnailSize,
            scale: NSScreen.main?.backingScaleFactor ?? 2.0,
            representationTypes: .all
        )
        
        thumbnailGenerator.generateBestRepresentation(for: request) { [weak self] thumbnail, error in
            guard let self = self else { return }
            
            let baseImage = thumbnail?.nsImage ?? NSWorkspace.shared.icon(forFile: url.path)
            
            // Apply customizations if item has appearance settings
            if let appearance = item.tileAppearance {
                FolderCustomizationService.shared.composeTileImage(
                    baseImage: baseImage,
                    appearance: appearance
                ) { [weak self] customizedImage in
                    guard let self = self else { return }
                    
                    let resultImage = customizedImage ?? baseImage
                    
                    // Cache to disk
                    self.cacheThumbnailToDisk(resultImage, cacheKey: cacheKey)
                    
                    // Cache to memory
                    self.memoryCacheQueue.async(flags: .barrier) {
                        self.memoryCache[cacheKey] = resultImage
                    }
                    
                    DispatchQueue.main.async {
                        completion(resultImage)
                    }
                }
            } else {
                // No customization, use base image
                self.cacheThumbnailToDisk(baseImage, cacheKey: cacheKey)
                
                self.memoryCacheQueue.async(flags: .barrier) {
                    self.memoryCache[cacheKey] = baseImage
                }
                
                DispatchQueue.main.async {
                    completion(baseImage)
                }
            }
        }
    }
    
    private func generateThumbnail(for url: URL, cacheKey: String, completion: @escaping (NSImage?) -> Void) {
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: thumbnailSize,
            scale: NSScreen.main?.backingScaleFactor ?? 2.0,
            representationTypes: .all
        )
        
        thumbnailGenerator.generateBestRepresentation(for: request) { [weak self] thumbnail, error in
            guard let self = self else { return }
            
            var resultImage: NSImage?
            
            if let thumbnail = thumbnail {
                resultImage = thumbnail.nsImage
                
                // Cache to disk
                self.cacheThumbnailToDisk(thumbnail.nsImage, cacheKey: cacheKey)
                
                // Cache to memory
                self.memoryCacheQueue.async(flags: .barrier) {
                    self.memoryCache[cacheKey] = thumbnail.nsImage
                }
            } else {
                // Fallback to file icon
                resultImage = NSWorkspace.shared.icon(forFile: url.path)
            }
            
            DispatchQueue.main.async {
                completion(resultImage)
            }
        }
    }
    
    private func cacheThumbnailToDisk(_ image: NSImage, cacheKey: String) {
        guard let tiffData = image.tiffRepresentation,
              let bitmapRep = NSBitmapImageRep(data: tiffData),
              let pngData = bitmapRep.representation(using: .png, properties: [:]) else {
            return
        }
        
        let cacheURL = cacheDirectory.appendingPathComponent("\(cacheKey).png")
        
        do {
            try pngData.write(to: cacheURL)
        } catch {
            AppLog.error("Failed to cache thumbnail: \(error.localizedDescription)")
        }
    }
    
    private func generateCacheKey(for item: QuickItem) -> String {
        // Create stable key from bookmark hash + modification date
        var keyComponents = item.bookmarkHash
        
        if let url = resolveURL(for: item),
           let resourceValues = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
           let modificationDate = resourceValues.contentModificationDate {
            let dateString = ISO8601DateFormatter().string(from: modificationDate)
            keyComponents += "_\(dateString)"
        }
        
        // Hash the combined key for consistent length
        let data = keyComponents.data(using: .utf8) ?? Data()
        #if canImport(CryptoKit)
        let hash = SHA256.hash(data: data)
        return hash.compactMap { String(format: "%02x", $0) }.joined()
        #else
        // Fallback: simple string fallback when CryptoKit is unavailable
        return String(data.hashValue, radix: 16)
        #endif
    }
    
    private func resolveURL(for item: QuickItem) -> URL? {
        // Try cached URL first
        if let cachedURL = item.lastResolvedURL,
           fileManager.fileExists(atPath: cachedURL.path) {
            return cachedURL
        }
        
        // Resolve from bookmark
        return BookmarkStore.shared.resolveBookmark(item.bookmarkData)
    }
    
    private func getFallbackIcon(for item: QuickItem) -> NSImage {
        if let url = item.lastResolvedURL {
            return NSWorkspace.shared.icon(forFile: url.path)
        } else {
            // Derive icon from file extension if available, using modern API on macOS 12+
            if let ext = item.displayName.split(separator: ".").last, !ext.isEmpty {
                if #available(macOS 12.0, *) {
                    let lower = String(ext).lowercased()
                    if let type = UTType(filenameExtension: lower) {
                        return NSWorkspace.shared.icon(for: type)
                    } else {
                        // Fallback to a generic data-type icon on modern macOS
                        return NSWorkspace.shared.icon(for: .data)
                    }
                } else {
                    // Older macOS fallback without using deprecated forFileType:
                    let temp = URL(fileURLWithPath: NSTemporaryDirectory())
                        .appendingPathComponent("quickfolder-dummy")
                        .appendingPathExtension(String(ext))
                    return NSWorkspace.shared.icon(forFile: temp.path)
                }
            }
            // Fallback generic document icon
            if #available(macOS 12.0, *) {
                return NSWorkspace.shared.icon(for: .item)
            } else {
                // Older macOS fallback generic document icon
                // Older macOS generic item icon without deprecated API
                let temp = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("quickfolder-generic")
                return NSWorkspace.shared.icon(forFile: temp.path)
            }
        }
    }
}

// MARK: - Cache Management

extension ThumbnailCache {
    func getCacheSize() -> Int64 {
        var totalSize: Int64 = 0
        
        do {
            let contents = try fileManager.contentsOfDirectory(at: cacheDirectory, includingPropertiesForKeys: [.fileSizeKey])
            for url in contents {
                if let resourceValues = try? url.resourceValues(forKeys: [.fileSizeKey]),
                   let fileSize = resourceValues.fileSize {
                    totalSize += Int64(fileSize)
                }
            }
        } catch {
            AppLog.error("Failed to calculate cache size: \(error.localizedDescription)")
        }
        
        return totalSize
    }
    
    func cleanupOldCache(olderThan days: Int = 30) {
        let cutoffDate = Date().addingTimeInterval(-TimeInterval(days * 24 * 60 * 60))
        
        thumbnailQueue.async { [weak self] in
            guard let self = self else { return }
            
            do {
                let contents = try self.fileManager.contentsOfDirectory(
                    at: self.cacheDirectory,
                    includingPropertiesForKeys: [.contentModificationDateKey]
                )
                
                for url in contents {
                    if let resourceValues = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
                       let modificationDate = resourceValues.contentModificationDate,
                       modificationDate < cutoffDate {
                        try self.fileManager.removeItem(at: url)
                    }
                }
            } catch {
                AppLog.error("Failed to cleanup old cache: \(error.localizedDescription)")
            }
        }
    }
    
    private func cleanupCacheIfNeeded() {
        let currentSize = getCacheSize()
        
        if currentSize > maxCacheSize {
            AppLog.info("Cache size (\(currentSize / 1024 / 1024) MB) exceeds limit, cleaning up...")
            
            do {
                let contents = try fileManager.contentsOfDirectory(
                    at: cacheDirectory,
                    includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey]
                )
                
                // Sort by access time (LRU)
                let sortedFiles = contents.compactMap { url -> (URL, Date, Int64)? in
                    guard let resourceValues = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                          let modDate = resourceValues.contentModificationDate,
                          let fileSize = resourceValues.fileSize else { return nil }
                    
                    let cacheKey = url.lastPathComponent
                    let accessTime = accessQueue.sync { accessTimes[cacheKey] } ?? modDate
                    
                    return (url, accessTime, Int64(fileSize))
                }.sorted { $0.1 < $1.1 } // Oldest first
                
                var sizeToRemove = currentSize - (maxCacheSize * 3 / 4) // Remove to 75% of limit
                
                for (url, _, fileSize) in sortedFiles {
                    if sizeToRemove <= 0 { break }
                    
                    do {
                        try fileManager.removeItem(at: url)
                        sizeToRemove -= fileSize
                        
                        // Remove from access tracking
                        let cacheKey = url.lastPathComponent
                        accessQueue.async {
                            self.accessTimes.removeValue(forKey: cacheKey)
                        }
                    } catch {
                        AppLog.error("Failed to remove cached file: \(error.localizedDescription)")
                    }
                }
                
                AppLog.info("Cache cleanup complete. Removed \((currentSize - getCacheSize()) / 1024 / 1024) MB")
            } catch {
                AppLog.error("Failed to cleanup cache: \(error.localizedDescription)")
            }
        }
    }
}