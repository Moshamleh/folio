import Foundation
import AppKit
#if canImport(CryptoKit)
import CryptoKit
#endif

// Temporary inline implementation until FolderTaggingService.swift is added to project
final class FolderTaggingService {
    static let shared = FolderTaggingService()
    private let q = DispatchQueue(label: "folio.tags", qos: .userInitiated)

    func readFinderTags(for url: URL) -> [String] {
        (try? url.resourceValues(forKeys: [.tagNamesKey]).tagNames) ?? []
    }

    /// Replace any existing Finder color tag with the given one (or clear if nil). Preserves non-color tags.
    func setFinderColorTag(for url: URL, to colorName: String?, undoManager: UndoManager?) {
        q.async {
            let values = (try? url.resourceValues(forKeys: [.tagNamesKey])) ?? URLResourceValues()
            var tags = values.tagNames ?? []

            let prevTags = tags
            // Remove any existing color tag
            tags.removeAll { FinderColorTag(rawValue: $0) != nil }
            // Add new color (if any)
            if let colorName { tags.append(colorName) }

            // Write back
            do {
                try (url as NSURL).setResourceValue(tags, forKey: .tagNamesKey)
                DispatchQueue.main.async {
                    undoManager?.registerUndo(withTarget: self) { svc in
                        svc.restoreTags(for: url, previous: prevTags, undoManager: undoManager)
                    }
                    undoManager?.setActionName(colorName != nil ? "Set Folder Color" : "Clear Folder Color")
                    NotificationCenter.default.post(name: .finderTagsDidChange, object: url)
                }
            } catch {
                // Optional: log error
                AppLog.error("Failed setting Finder tags: \(error.localizedDescription)")
            }
        }
    }

    private func restoreTags(for url: URL, previous: [String], undoManager: UndoManager?) {
        q.async {
            do {
                try (url as NSURL).setResourceValue(previous, forKey: .tagNamesKey)
                DispatchQueue.main.async {
                    undoManager?.registerUndo(withTarget: self) { svc in
                        // redo back to the color we overwrote; minimal support
                        let color = previous.first(where: { FinderColorTag(rawValue: $0) != nil })
                        svc.setFinderColorTag(for: url, to: color, undoManager: undoManager)
                    }
                    undoManager?.setActionName("Undo Folder Color")
                    NotificationCenter.default.post(name: .finderTagsDidChange, object: url)
                }
            } catch {
                AppLog.error("Failed restoring Finder tags: \(error.localizedDescription)")
            }
        }
    }
}

extension Notification.Name {
    static let finderTagsDidChange = Notification.Name("finderTagsDidChange")
}



struct ExportableConfiguration: Codable {
    let version: String
    let exportDate: Date
    let appConfig: ExportableAppConfig
    let groups: [ExportableGroup]
    
    struct ExportableAppConfig: Codable {
        let theme: AppTheme
        let sizePreset: SizePreset
        let pinned: Bool
        let launchAtLogin: Bool
        let windowSize: CGSize
        let isFirstLaunch: Bool
    }
    
    struct ExportableGroup: Codable {
        let id: UUID
        let name: String
        let items: [ExportableItem]
    }
    
    struct ExportableItem: Codable {
        let id: UUID
        let displayName: String
        let customLabel: String?
        let isNew: Bool
        let dateAdded: Date
        let lastAccessed: Date?
        let accessCount: Int
        let bookmarkReference: String // Safe reference instead of raw bookmark data
        let lastResolvedPath: String? // For rebinding assistance
    }
}

class ConfigurationManager: ObservableObject {
    static let shared = ConfigurationManager()
    
    // Cache last portable set for HUD-triggered rebind action
    private(set) var lastPortableForRebind: [ConfigExport.PortableItem] = []
    
    private init() {}
    
    func triggerRebindLastImport() {
        guard !lastPortableForRebind.isEmpty else { return }
        let app = AppConfig.shared
        BookmarkRebinder.shared.rebind(portableItems: lastPortableForRebind) { p, item in
            var mutableItem = item
            
            if let gid = p.groupID, let idx = app.groups.firstIndex(where: { $0.id == gid }) {
                if !app.groups[idx].items.contains(where: { $0.bookmarkHash == mutableItem.bookmarkHash }) {
                    app.groups[idx].items.append(mutableItem)
                }
            } else {
                if !app.pinnedShortcuts.contains(where: { $0.bookmarkHash == mutableItem.bookmarkHash }) {
                    // If no explicit tint is set, mirror from Finder color tag
                    if mutableItem.tileAppearance?.tint == nil, let url = BookmarkStore.shared.resolveBookmark(mutableItem.bookmarkData) {
                        let tags = FolderTaggingService.shared.readFinderTags(for: url)
                        var appearance = mutableItem.tileAppearance ?? TileAppearance()
                        appearance.tint = TintOption.fromFinderTags(tags)
                        // If the resolved tint is .none, keep appearance if other fields exist; else nil
                        if let tint = appearance.tint, tint == .none { appearance.tint = nil }
                        mutableItem.tileAppearance = (appearance.tint == nil && appearance.overlayImageBookmark == nil) ? nil : appearance
                    }
                    app.pinnedShortcuts.append(mutableItem)
                    NotificationCenter.default.post(name: .finderTagsDidChange, object: BookmarkStore.shared.resolveBookmark(mutableItem.bookmarkData))
                }
            }
        }
    }
    
    // MARK: - Legacy Export (kept) + New Portable Export
    
    func buildPortableExport() -> ConfigExport {
        let app = AppConfig.shared
        let prefs = ConfigExport.Prefs(
            theme: app.theme,
            sizePreset: app.sizePreset,
            pinned: app.pinned,
            launchAtLogin: app.launchAtLogin,
            gridDensity: app.gridDensity,
            gridSpacingValue: app.gridSpacingValue
        )
        // Groups -> Portable
        let portableGroups: [ConfigExport.PortableGroup] = app.groups.map { g in
            let items = g.items.compactMap { ConfigExport.PortableItem.fromQuickItem($0, groupID: g.id) }
            return ConfigExport.PortableGroup(id: g.id, name: g.name, items: items)
        }
        // Pinned
        let portablePinned = app.pinnedShortcuts.compactMap { ConfigExport.PortableItem.fromQuickItem($0, groupID: nil) }
        // Recents
        let portableRecents = app.recents.compactMap { ConfigExport.PortableRecent.fromRecent($0) }
        return ConfigExport(
            version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0",
            exportDate: Date(),
            prefs: prefs,
            groups: portableGroups,
            pinnedShortcuts: portablePinned,
            recents: portableRecents
        )
    }
    
    // MARK: - Export Configuration (legacy schema)
    
    func exportConfiguration() -> ExportableConfiguration {
        let appConfig = AppConfig.shared
        
        let exportableAppConfig = ExportableConfiguration.ExportableAppConfig(
            theme: appConfig.theme,
            sizePreset: appConfig.sizePreset,
            pinned: appConfig.pinned,
            launchAtLogin: appConfig.launchAtLogin,
            windowSize: appConfig.windowSize,
            isFirstLaunch: appConfig.isFirstLaunch
        )
        
        // For now, we only have one group (Main), but structure for future groups
        let mainGroup = ExportableConfiguration.ExportableGroup(
            id: UUID(), // Main group ID
            name: "Main",
            items: appConfig.items.map { item in
                ExportableConfiguration.ExportableItem(
                    id: item.id,
                    displayName: item.displayName,
                    customLabel: item.customLabel,
                    isNew: item.isNew,
                    dateAdded: item.createdAt,
                    lastAccessed: item.lastAccessedAt,
                    accessCount: 0,
                    bookmarkReference: item.bookmarkHash, // Use hash as safe reference
                    lastResolvedPath: item.lastResolvedURL?.path
                )
            }
        )
        
        return ExportableConfiguration(
            version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0",
            exportDate: Date(),
            appConfig: exportableAppConfig,
            groups: [mainGroup]
        )
    }
    
    func saveConfigurationToFile() {
        let savePanel = NSSavePanel()
        savePanel.title = "Export Configuration"
        savePanel.nameFieldStringValue = "QuickFolder-Backup.json"
        savePanel.allowedContentTypes = [.json]
        savePanel.canCreateDirectories = true
        
        savePanel.begin { response in
            guard response == .OK, let url = savePanel.url else { return }
            
            do {
                let portable = self.buildPortableExport()
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
                encoder.dateEncodingStrategy = .iso8601
                let data = try encoder.encode(portable)
                try data.write(to: url)
                
                DispatchQueue.main.async {
                    InfoHUDCenter.success("Configuration exported", actionTitle: "Reveal in Finder", actionURL: url)
                }
            } catch {
                DispatchQueue.main.async {
                    InfoHUDCenter.error("Export failed")
                }
            }
        }
    }
    
    // MARK: - Import Configuration
    
    func importConfigurationFromFile() {
        let openPanel = NSOpenPanel()
        openPanel.title = "Import Configuration"
        openPanel.allowedContentTypes = [.json]
        openPanel.allowsMultipleSelection = false
        
        openPanel.begin { (response: NSApplication.ModalResponse) in
            guard response == .OK, let url = openPanel.urls.first else { return }
            
            do {
                let data = try Data(contentsOf: url)
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                // Try new portable first
                if let cfg = try? decoder.decode(ConfigExport.self, from: data) {
                    self.mergePortableConfiguration(cfg)
                } else {
                    // Fallback to legacy export schema
                    let legacy = try JSONDecoder().decode(ExportableConfiguration.self, from: data)
                    self.promptForImportStrategy(configuration: legacy)
                }
            } catch {
                DispatchQueue.main.async {
                    InfoHUDCenter.error("Import failed")
                }
            }
        }
    }
    
    private func promptForImportStrategy(configuration: ExportableConfiguration) {
        let alert = NSAlert()
        alert.messageText = "Import Configuration"
        alert.informativeText = "How would you like to import this configuration?"
        
        alert.addButton(withTitle: "Merge with Current")
        alert.addButton(withTitle: "Replace Current")
        alert.addButton(withTitle: "Cancel")
        
        alert.alertStyle = .informational
        
        let response = alert.runModal()
        
        switch response {
        case .alertFirstButtonReturn:
            importConfiguration(configuration, strategy: .merge)
        case .alertSecondButtonReturn:
            importConfiguration(configuration, strategy: .replace)
        default:
            break
        }
    }
    
    private func importConfiguration(_ configuration: ExportableConfiguration, strategy: ImportStrategy) {
        let appConfig = AppConfig.shared
        
        // Import app settings
        appConfig.theme = configuration.appConfig.theme
        appConfig.sizePreset = configuration.appConfig.sizePreset
        appConfig.pinned = configuration.appConfig.pinned
        appConfig.launchAtLogin = configuration.appConfig.launchAtLogin
        appConfig.customWindowSize = configuration.appConfig.windowSize
        
        // Import items
        var itemsToImport: [ExportableConfiguration.ExportableItem] = []
        
        for group in configuration.groups {
            itemsToImport.append(contentsOf: group.items)
        }
        
        if strategy == .replace {
            appConfig.items.removeAll()
        }
        
        // Process each item for rebinding
        var successfulImports = 0
        var failedImports = 0
        
        for exportableItem in itemsToImport {
            if let quickItem = rebindItem(exportableItem) {
                // Check for duplicates if merging
                if strategy == .merge {
                    if appConfig.isDuplicate(quickItem) != nil {
                        continue // Skip duplicate
                    }
                }
                
                _ = appConfig.addItem(quickItem)
                successfulImports += 1
            } else {
                failedImports += 1
            }
        }
        
        // Save the updated configuration
        Persistence.shared.saveConfig()
        
        // HUD result + suggest rebind with one-click
        InfoHUDCenter.success("Imported — Rebind now?", actionTitle: "Rebind", actionURL: URL(fileURLWithPath: "/"))
    }
    
    // Merge new portable export
    private func mergePortableConfiguration(_ cfg: ConfigExport) {
        let app = AppConfig.shared
        // prefs
        app.theme = cfg.prefs.theme
        app.sizePreset = cfg.prefs.sizePreset
        app.pinned = cfg.prefs.pinned
        app.launchAtLogin = cfg.prefs.launchAtLogin
        app.gridDensity = cfg.prefs.gridDensity
        app.gridSpacingValue = cfg.prefs.gridSpacingValue
        
        // Build map for groups by id or create missing
        var groupMap: [UUID: Group] = Dictionary(uniqueKeysWithValues: app.groups.map { ($0.id, $0) })
        for pg in cfg.groups {
            if groupMap[pg.id] == nil {
                groupMap[pg.id] = Group(name: pg.name)
            }
        }
        // Merge items
        func upsert(_ p: ConfigExport.PortableItem) {
            let url = URL(fileURLWithPath: p.path)
            let hashKey: String = p.fileID ?? {
                let data = (url.standardizedFileURL.path).data(using: String.Encoding.utf8) ?? Data()
                #if canImport(CryptoKit)
                let h = SHA256.hash(data: data)
                return h.compactMap { String(format: "%02x", $0) }.joined()
                #else
                return String(data.hashValue, radix: 16)
                #endif
            }()
            // Dedup by QuickItem uniqueID/bookmarkHash or path-hash fallback
            let existsInAny = app.groups.contains { g in g.items.contains { $0.uniqueID == hashKey || $0.bookmarkHash == hashKey } }
            if existsInAny { return }
            // we don't create bookmarks here; rebinder will do it
        }
        // Keep portable items for rebinding
        var allPortable: [ConfigExport.PortableItem] = []
        cfg.groups.forEach { allPortable.append(contentsOf: $0.items) }
        allPortable.append(contentsOf: cfg.pinnedShortcuts)
        self.lastPortableForRebind = allPortable
        
        AppConfig.shared.saveConfiguration()
        // Offer rebind now
        InfoHUDCenter.success("Imported — Rebind now?", actionTitle: "Rebind", actionURL: URL(fileURLWithPath: "/"))
    }
    
    private func rebindItem(_ exportableItem: ExportableConfiguration.ExportableItem) -> QuickItem? {
        // Try to find the file using the last resolved path
        if let lastPath = exportableItem.lastResolvedPath {
            let url = URL(fileURLWithPath: lastPath)
            if FileManager.default.fileExists(atPath: url.path) {
                // File still exists at the same location
                if let bookmarkData = BookmarkStore.shared.createBookmark(for: url) {
                    var item = QuickItem(
                        displayName: exportableItem.displayName,
                        bookmarkData: bookmarkData,
                        resolvedURL: url,
                        customLabel: exportableItem.customLabel
                    )
                    // Preserve legacy metadata where sensible
                    item.isNewUntil = nil
                    item.lastAccessedAt = exportableItem.lastAccessed ?? item.lastAccessedAt
                    return item
                }
            }
        }
        
        // File not found at original location, prompt user to locate it
        return promptUserToLocateFile(exportableItem)
    }
    
    private func promptUserToLocateFile(_ exportableItem: ExportableConfiguration.ExportableItem) -> QuickItem? {
        let alert = NSAlert()
        alert.messageText = "Locate File"
        alert.informativeText = "The file '\(exportableItem.displayName)' could not be found at its original location. Would you like to locate it manually?"
        
        alert.addButton(withTitle: "Locate File")
        alert.addButton(withTitle: "Skip")
        
        let response = alert.runModal()
        
        guard response == .alertFirstButtonReturn else { return nil }
        
        let openPanel = NSOpenPanel()
        openPanel.title = "Locate '\(exportableItem.displayName)'"
        openPanel.nameFieldStringValue = exportableItem.displayName
        openPanel.allowsMultipleSelection = false
        openPanel.canChooseDirectories = true
        openPanel.canChooseFiles = true
        
        guard openPanel.runModal() == .OK,
              let url = openPanel.urls.first,
              let bookmarkData = BookmarkStore.shared.createBookmark(for: url) else {
            return nil
        }
        
        var item = QuickItem(
            displayName: exportableItem.displayName,
            bookmarkData: bookmarkData,
            resolvedURL: url,
            customLabel: exportableItem.customLabel
        )
        item.isNewUntil = nil
        item.lastAccessedAt = exportableItem.lastAccessed ?? item.lastAccessedAt
        return item
    }
    
    // MARK: - Helper Methods
    
    private func showSuccessAlert(message: String) {
        let alert = NSAlert()
        alert.messageText = "Success"
        alert.informativeText = message
        alert.alertStyle = .informational
        alert.runModal()
    }
    
    private func showErrorAlert(message: String) {
        let alert = NSAlert()
        alert.messageText = "Error"
        alert.informativeText = message
        alert.alertStyle = .critical
        alert.runModal()
    }
}

enum ImportStrategy {
    case merge
    case replace
}