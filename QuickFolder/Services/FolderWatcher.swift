import Foundation
import CoreServices
import UniformTypeIdentifiers

class FolderWatcher: ObservableObject {
    static let shared = FolderWatcher()
    
    private var eventStreams: [FSEventStreamRef] = []
    private var streamContexts: [UnsafeMutablePointer<FSEventStreamContext>] = []
    private var debounceWorkItems: [String: DispatchWorkItem] = [:]
    // Phase 3: allow adaptive debounce for bursts
    private var debounceInterval: TimeInterval = 0.3
    private var recentEventTimestamps: [TimeInterval] = []
    private let adaptWindow: TimeInterval = 1.5
    private let minDebounce: TimeInterval = 0.2
    private let maxDebounce: TimeInterval = 0.8
    private let processingQueue = DispatchQueue(label: "com.grm.quickfolder.filewatcher", qos: .utility)
    
    // Temporary/incomplete file extensions to ignore
    private let ignoredExtensions: Set<String> = [
        "download", "crdownload", "part", "tmp", "temp",
        "filepart", "opdownload", "!ut", "bc!", "partial"
    ]
    
    private init() {}
    
    func startWatching(folders: [WatchedFolder]) {
        stopWatching()
        
        for folder in folders where folder.isActive {
            startWatching(folder: folder)
        }
    }
    
    private func startWatching(folder: WatchedFolder) {
        guard let url = withSecurityScope(bookmark: folder.folderBookmark, operation: { $0 }) else {
            AppLog.error("Failed to resolve bookmark for watched folder: \(folder.name)")
            return
        }
        
        let pathsToWatch = [url.path] as CFArray
        let flags = UInt32(kFSEventStreamCreateFlagUseCFTypes | 
                          kFSEventStreamCreateFlagFileEvents |
                          kFSEventStreamCreateFlagWatchRoot)
        
        let context = UnsafeMutablePointer<FSEventStreamContext>.allocate(capacity: 1)
        streamContexts.append(context)
        context.pointee = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        
        let callback: FSEventStreamCallback = { (streamRef, clientCallBackInfo, numEvents, eventPaths, eventFlags, eventIds) in
            guard let info = clientCallBackInfo else { return }
            let watcher = Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue()
            watcher.handleFSEvents(numEvents: numEvents, eventPaths: eventPaths, eventFlags: eventFlags)
        }
        
        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            callback,
            context,
            pathsToWatch,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.1, // Latency
            flags
        ) else {
            context.deallocate()
            AppLog.error("Failed to create FSEventStream for: \(folder.name)")
            return
        }
        
        FSEventStreamSetDispatchQueue(stream, processingQueue)
        
        if FSEventStreamStart(stream) {
            eventStreams.append(stream)
            AppLog.info("Started watching folder: \(folder.name) at \(url.path)")
        } else {
            FSEventStreamRelease(stream)
            if let index = streamContexts.firstIndex(of: context) {
                streamContexts.remove(at: index)
            }
            context.deallocate()
            AppLog.error("Failed to start FSEventStream for: \(folder.name)")
        }
    }
    
    func stopWatching() {
        for stream in eventStreams {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
        eventStreams.removeAll()
        
        // Deallocate all contexts
        for context in streamContexts {
            context.deallocate()
        }
        streamContexts.removeAll()
        
        // Cancel all debounce work items
        for workItem in debounceWorkItems.values {
            workItem.cancel()
        }
        debounceWorkItems.removeAll()
        
        AppLog.info("Stopped watching all folders")
    }
    
    private func handleFSEvents(numEvents: Int, eventPaths: UnsafeRawPointer?, eventFlags: UnsafePointer<FSEventStreamEventFlags>?) {
        guard let eventPaths = eventPaths,
              let eventFlags = eventFlags else { return }
        
        let paths = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue() as! [String]
        
        let now = CFAbsoluteTimeGetCurrent()
        recentEventTimestamps.append(now)
        // Trim to last adaptWindow seconds
        recentEventTimestamps = recentEventTimestamps.filter { now - $0 <= adaptWindow }
        // Adapt debounce: more than 20 events within window -> increase debounce; otherwise decrease toward min
        if recentEventTimestamps.count > 20 {
            debounceInterval = min(maxDebounce, debounceInterval + 0.1)
        } else {
            debounceInterval = max(minDebounce, debounceInterval - 0.05)
        }

        for i in 0..<numEvents {
            let path = paths[i]
            let flags = eventFlags[i]
            
            // Only process file creation and rename events
            if flags & UInt32(kFSEventStreamEventFlagItemCreated) != 0 ||
               flags & UInt32(kFSEventStreamEventFlagItemRenamed) != 0 {
                
                // Debounce events for the same path
                debounceEvent(for: path)
            }
        }
    }
    
    private func debounceEvent(for path: String) {
        // Cancel existing work item for this path
        debounceWorkItems[path]?.cancel()
        
        // Create new work item
        let workItem = DispatchWorkItem { [weak self] in
            self?.processFileEvent(at: path)
            self?.debounceWorkItems.removeValue(forKey: path)
        }
        
        debounceWorkItems[path] = workItem
        processingQueue.asyncAfter(deadline: .now() + debounceInterval, execute: workItem)
    }
    
    private func processFileEvent(at path: String) {
        let url = URL(fileURLWithPath: path)
        
        // Skip if file doesn't exist (might have been deleted)
        guard FileManager.default.fileExists(atPath: path) else { return }
        
        // Skip directories
        var isDirectory: ObjCBool = false
        FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
        guard !isDirectory.boolValue else { return }
        
        // Skip temporary/incomplete files
        let fileExtension = url.pathExtension.lowercased()
        guard !ignoredExtensions.contains(fileExtension) else {
            AppLog.debug("Skipping temporary file: \(url.lastPathComponent)")
            return
        }
        
        // Skip hidden files
        guard !url.lastPathComponent.hasPrefix(".") else { return }
        
        // Get file UTType
        let utType = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType
        
        AppLog.debug("Processing file event: \(url.lastPathComponent)")
        
        // Process through rules engine
        DispatchQueue.main.async {
            RulesEngine.shared.processFile(url: url, utType: utType)
        }
    }
    
    deinit {
        stopWatching()
    }
}