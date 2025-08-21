import Foundation
import Combine

// MARK: - Recent Destination Model

struct RecentDestination: Codable, Identifiable {
    let id: UUID
    let name: String
    let folderBookmark: Data
    var lastUsedAt: Date
    var uniqueID: String // same identity scheme as files
    
    init(name: String, folderBookmark: Data, uniqueID: String) {
        self.id = UUID()
        self.name = name
        self.folderBookmark = folderBookmark
        self.lastUsedAt = Date()
        self.uniqueID = uniqueID
    }
}

enum AppTheme: String, CaseIterable, Codable {
    case light = "light"
    case dark = "dark"
    case glass = "glass"
    
    var displayName: String {
        switch self {
        case .light: return "Light"
        case .dark: return "Dark"
        case .glass: return "Glass"
        }
    }
    
    var requiresPro: Bool {
        return self == .glass
    }
    
    static var availableThemes: [AppTheme] {
        if LicenseManager.shared.status.isPro {
            return allCases
        } else {
            return [.light, .dark]
        }
    }
}

enum SizePreset: String, CaseIterable, Codable {
    case small = "S"
    case medium = "M"
    case large = "L"
    
    var displayName: String {
        switch self {
        case .small: return "Small"
        case .medium: return "Medium"
        case .large: return "Large"
        }
    }
    
    var windowSize: CGSize {
        switch self {
        case .small: return CGSize(width: 320, height: 280)
        case .medium: return CGSize(width: 420, height: 360)
        case .large: return CGSize(width: 520, height: 440)
        }
    }
    
    var tileSize: CGFloat {
        switch self {
        case .small: return 96
        case .medium: return 112
        case .large: return 128
        }
    }
    
    var columns: Int {
        switch self {
        case .small: return 3
        case .medium: return 3
        case .large: return 4
        }
    }
}

struct DisplayFrame: Codable {
    let x: CGFloat
    let y: CGFloat
    let width: CGFloat
    let height: CGFloat
    
    var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }
    
    init(from rect: CGRect) {
        self.x = rect.origin.x
        self.y = rect.origin.y
        self.width = rect.size.width
        self.height = rect.size.height
    }
}

struct RecentEntry: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case file, folder }
    var id: UUID = UUID()
    var bookmarkData: Data
    var displayName: String
    var kind: Kind
    var lastOpenedAt: Date
}

// Inline to ensure target membership — if a separate HotkeyBinding.swift exists but is not compiled,
// this guarantees the type is available for AppConfig and HotkeyManager.
struct HotkeyBinding: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var folderID: UUID
    var keyCombo: String // e.g., "opt+1"
}

class AppConfig: ObservableObject, Codable {
    enum GridDirection { case up, down, left, right, home, end, pageUp, pageDown }
    static let shared = AppConfig()
    
    // Feature flags
    @Published var experimentalZSRP: Bool = false
    @Published var debugLogZSRP: Bool = false
    
    @Published var theme: AppTheme = .dark
    @Published var sizePreset: SizePreset = .medium
    @Published var pinned: Bool = true
    @Published var items: [QuickItem] = [] // Legacy - will be migrated to groups
    
    // Grid density and advanced spacing
    @Published var gridDensity: GridDensity = .comfortable
    @Published var gridSpacingValue: Double = 50 // 0...100
    @Published var isFirstLaunch: Bool = true
    @Published var perDisplayFrames: [String: DisplayFrame] = [:]
    @Published var lastDisplayID: String?
    @Published var customWindowSize: CGSize?
    @Published var launchAtLogin: Bool = false
    @Published var automaticallyInstallUpdates: Bool = true
    @Published var selectedItems: Set<UUID> = []
    @Published var groups: [Group] = []
    @Published var watchedFolders: [WatchedFolder] = []
    @Published var rules: [AutoRule] = []
    @Published var currentGroupID: UUID?
    @Published var downloadsBookmark: Data?
    @Published var recentDestinations: [RecentDestination] = []

    // New: Recents and Pinned
    @Published var recents: [RecentEntry] = []              // max 12
    @Published var pinnedShortcuts: [QuickItem] = []        // optional reuse
    @Published var hotkeys: [HotkeyBinding] = []            // per-folder global hotkeys

    // New onboarding and menu toggles
    @Published var onboardingCompleted: Bool = false
    @Published var showDownloadsInMenu: Bool = true // default ON
    @Published var pinOnDrop: Bool = false // default OFF

    // New window behavior preferences
    @Published var hideOnDeactivate: Bool = false
    @Published var showNearStatusItem: Bool = true
    @Published var rememberPositionPerDisplay: Bool = true
    @Published var showOnAllSpaces: Bool = true
    @Published var globalWindowFrame: DisplayFrame? = nil

    // File open behavior
    @Published var openInsideFolioQuickLook: Bool = true // default ON

    // Runtime guard to prevent double first-focus animation
    @Published var hasPerformedInitialShow: Bool = false

    // Keyboard navigation
    @Published var focusedItemID: UUID? = nil

    // Search query (not persisted)
    @Published var query: String = ""

    // First-run checklist and suggestions state
    @Published var firstRunChecklistDismissed: Bool = false
    @Published var didFirstRunLiveDownloads: Bool = false
    @Published var didFirstRunCmdK: Bool = false
    @Published var didFirstRunHotkeys: Bool = false
    @Published var smartSuggestionsDismissed: Bool = false

    private enum CodingKeys: String, CodingKey {
        case theme, sizePreset, pinned, items, isFirstLaunch
        case gridDensity, gridSpacingValue
        case perDisplayFrames, lastDisplayID, customWindowSize, launchAtLogin, automaticallyInstallUpdates
        case groups, watchedFolders, rules, currentGroupID, downloadsBookmark, recentDestinations
        case recents, pinnedShortcuts, hotkeys, onboardingCompleted, showDownloadsInMenu, pinOnDrop
        case hideOnDeactivate, showNearStatusItem, rememberPositionPerDisplay, showOnAllSpaces, globalWindowFrame
        case openInsideFolioQuickLook
        case focusedItemID
        case firstRunChecklistDismissed, didFirstRunLiveDownloads, didFirstRunCmdK, didFirstRunHotkeys, smartSuggestionsDismissed
        case experimentalZSRP, debugLogZSRP
    }
    
    init() {
        // Load from persistence on init
        Persistence.shared.loadConfig()
        
        // Initialize focus to first item when available
        focusedItemID = items.first?.id
    }
    
    required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        theme = try container.decodeIfPresent(AppTheme.self, forKey: .theme) ?? .dark
        sizePreset = try container.decodeIfPresent(SizePreset.self, forKey: .sizePreset) ?? .medium
        pinned = try container.decodeIfPresent(Bool.self, forKey: .pinned) ?? true
        items = try container.decodeIfPresent([QuickItem].self, forKey: .items) ?? []
        isFirstLaunch = try container.decodeIfPresent(Bool.self, forKey: .isFirstLaunch) ?? true

        // New grid settings
        gridDensity = try container.decodeIfPresent(GridDensity.self, forKey: .gridDensity) ?? .comfortable
        gridSpacingValue = try container.decodeIfPresent(Double.self, forKey: .gridSpacingValue) ?? 50

        perDisplayFrames = try container.decodeIfPresent([String: DisplayFrame].self, forKey: .perDisplayFrames) ?? [:]
        lastDisplayID = try container.decodeIfPresent(String.self, forKey: .lastDisplayID)
        customWindowSize = try container.decodeIfPresent(CGSize.self, forKey: .customWindowSize)
        launchAtLogin = try container.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        automaticallyInstallUpdates = try container.decodeIfPresent(Bool.self, forKey: .automaticallyInstallUpdates) ?? true
        groups = try container.decodeIfPresent([Group].self, forKey: .groups) ?? []
        watchedFolders = try container.decodeIfPresent([WatchedFolder].self, forKey: .watchedFolders) ?? []
        rules = try container.decodeIfPresent([AutoRule].self, forKey: .rules) ?? []
        currentGroupID = try container.decodeIfPresent(UUID.self, forKey: .currentGroupID)
        downloadsBookmark = try container.decodeIfPresent(Data.self, forKey: .downloadsBookmark)
        recentDestinations = try container.decodeIfPresent([RecentDestination].self, forKey: .recentDestinations) ?? []

        // New data
        recents = try container.decodeIfPresent([RecentEntry].self, forKey: .recents) ?? []
        pinnedShortcuts = try container.decodeIfPresent([QuickItem].self, forKey: .pinnedShortcuts) ?? []
        hotkeys = try container.decodeIfPresent([HotkeyBinding].self, forKey: .hotkeys) ?? []
        onboardingCompleted = try container.decodeIfPresent(Bool.self, forKey: .onboardingCompleted) ?? false
        showDownloadsInMenu = try container.decodeIfPresent(Bool.self, forKey: .showDownloadsInMenu) ?? true
        pinOnDrop = try container.decodeIfPresent(Bool.self, forKey: .pinOnDrop) ?? false
        
        // New toggles
        hideOnDeactivate = try container.decodeIfPresent(Bool.self, forKey: .hideOnDeactivate) ?? false
        showNearStatusItem = try container.decodeIfPresent(Bool.self, forKey: .showNearStatusItem) ?? true
        rememberPositionPerDisplay = try container.decodeIfPresent(Bool.self, forKey: .rememberPositionPerDisplay) ?? true
        showOnAllSpaces = try container.decodeIfPresent(Bool.self, forKey: .showOnAllSpaces) ?? true
        globalWindowFrame = try container.decodeIfPresent(DisplayFrame.self, forKey: .globalWindowFrame)
        openInsideFolioQuickLook = try container.decodeIfPresent(Bool.self, forKey: .openInsideFolioQuickLook) ?? true
        focusedItemID = try container.decodeIfPresent(UUID.self, forKey: .focusedItemID)
        
        // First-run additions
        firstRunChecklistDismissed = try container.decodeIfPresent(Bool.self, forKey: .firstRunChecklistDismissed) ?? false
        didFirstRunLiveDownloads = try container.decodeIfPresent(Bool.self, forKey: .didFirstRunLiveDownloads) ?? false
        didFirstRunCmdK = try container.decodeIfPresent(Bool.self, forKey: .didFirstRunCmdK) ?? false
        didFirstRunHotkeys = try container.decodeIfPresent(Bool.self, forKey: .didFirstRunHotkeys) ?? false
        smartSuggestionsDismissed = try container.decodeIfPresent(Bool.self, forKey: .smartSuggestionsDismissed) ?? false
        
        // Migration: Initialize default groups and rules if needed
        performMigration()
        
        // Default: keep ZSRP off unless toggled or feature-flags
        #if DEBUG
        experimentalZSRP = true
        debugLogZSRP = false
        #endif
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(theme, forKey: .theme)
        try container.encode(sizePreset, forKey: .sizePreset)
        try container.encode(pinned, forKey: .pinned)
        try container.encode(items, forKey: .items)
        try container.encode(isFirstLaunch, forKey: .isFirstLaunch)

        // New grid settings
        try container.encode(gridDensity, forKey: .gridDensity)
        try container.encode(gridSpacingValue, forKey: .gridSpacingValue)

        try container.encode(perDisplayFrames, forKey: .perDisplayFrames)
        try container.encode(lastDisplayID, forKey: .lastDisplayID)
        try container.encode(customWindowSize, forKey: .customWindowSize)
        try container.encode(launchAtLogin, forKey: .launchAtLogin)
        try container.encode(automaticallyInstallUpdates, forKey: .automaticallyInstallUpdates)
        try container.encode(groups, forKey: .groups)
        try container.encode(watchedFolders, forKey: .watchedFolders)
        try container.encode(rules, forKey: .rules)
        try container.encode(currentGroupID, forKey: .currentGroupID)
        try container.encodeIfPresent(downloadsBookmark, forKey: .downloadsBookmark)
        try container.encode(recentDestinations, forKey: .recentDestinations)

        // New data
        try container.encode(recents, forKey: .recents)
        try container.encode(pinnedShortcuts, forKey: .pinnedShortcuts)
        try container.encode(hotkeys, forKey: .hotkeys)
        try container.encode(onboardingCompleted, forKey: .onboardingCompleted)
        try container.encode(showDownloadsInMenu, forKey: .showDownloadsInMenu)
        try container.encode(pinOnDrop, forKey: .pinOnDrop)
        
        // New toggles
        try container.encode(hideOnDeactivate, forKey: .hideOnDeactivate)
        try container.encode(showNearStatusItem, forKey: .showNearStatusItem)
        try container.encode(rememberPositionPerDisplay, forKey: .rememberPositionPerDisplay)
        try container.encode(showOnAllSpaces, forKey: .showOnAllSpaces)
        try container.encodeIfPresent(globalWindowFrame, forKey: .globalWindowFrame)
        try container.encode(openInsideFolioQuickLook, forKey: .openInsideFolioQuickLook)
        try container.encodeIfPresent(focusedItemID, forKey: .focusedItemID)
        
        // First-run additions
        try container.encode(firstRunChecklistDismissed, forKey: .firstRunChecklistDismissed)
        try container.encode(didFirstRunLiveDownloads, forKey: .didFirstRunLiveDownloads)
        try container.encode(didFirstRunCmdK, forKey: .didFirstRunCmdK)
        try container.encode(didFirstRunHotkeys, forKey: .didFirstRunHotkeys)
        try container.encode(smartSuggestionsDismissed, forKey: .smartSuggestionsDismissed)
        
        // Feature flags
        try container.encode(experimentalZSRP, forKey: .experimentalZSRP)
        try container.encode(debugLogZSRP, forKey: .debugLogZSRP)
    }
    
    var windowSize: CGSize {
        return customWindowSize ?? sizePreset.windowSize
    }
    
    // Grid density mapping
    enum GridDensity: String, Codable, CaseIterable { case compact, comfortable, spacious }
    
    var computedTileSize: CGFloat {
        // Base from sizePreset, adjust with density and fine control
        let base = sizePreset.tileSize
        let densityFactor: CGFloat = {
            switch gridDensity {
            case .compact: return 0.9
            case .comfortable: return 1.0
            case .spacious: return 1.1
            }
        }()
        let sliderFactor = CGFloat(0.85 + (gridSpacingValue/100.0) * 0.3) // 0.85…1.15
        return max(72, min(160, base * densityFactor * sliderFactor))
    }
    
    var computedInterItemSpacing: CGFloat {
        let base: CGFloat = 10
        let densityAdd: CGFloat = {
            switch gridDensity {
            case .compact: return -2
            case .comfortable: return 0
            case .spacious: return 4
            }
        }()
        let sliderAdd = CGFloat((gridSpacingValue - 50.0) / 10.0) // -5…+5
        return max(4, min(24, base + densityAdd + sliderAdd))
    }
    
    var computedLabelLineLimit: Int { gridDensity == .compact ? 1 : 2 }
    
    @discardableResult
    func addItem(_ item: QuickItem) -> Bool {
        guard items.count < 16 else { return false }
        
        // Check for duplicates
        if items.contains(where: { $0.bookmarkHash == item.bookmarkHash }) {
            return false // Duplicate found
        }
        
        items.append(item)
        save()
        return true
    }
    
    func isDuplicate(_ item: QuickItem) -> QuickItem? {
        return items.first { $0.bookmarkHash == item.bookmarkHash }
    }
    
    func removeItem(_ item: QuickItem) {
        items.removeAll { $0.id == item.id }
        selectedItems.remove(item.id)
        save()
    }
    
    func removeItems(_ itemsToRemove: [QuickItem]) {
        let idsToRemove = Set(itemsToRemove.map { $0.id })
        items.removeAll { idsToRemove.contains($0.id) }
        selectedItems.subtract(idsToRemove)
        save()
    }
    
    func moveItem(from sourceIndex: Int, to destinationIndex: Int) {
        guard sourceIndex != destinationIndex,
              sourceIndex >= 0, sourceIndex < items.count,
              destinationIndex >= 0, destinationIndex <= items.count else { return }
        
        let item = items.remove(at: sourceIndex)
        let adjustedDestination = destinationIndex > sourceIndex ? destinationIndex - 1 : destinationIndex
        items.insert(item, at: adjustedDestination)
        save()
    }
    
    func updateItemLabel(_ itemId: UUID, label: String?) {
        if let index = items.firstIndex(where: { $0.id == itemId }) {
            items[index].customLabel = label
            save()
        }
        
        // Also update in groups
        for groupIndex in groups.indices {
            if let itemIndex = groups[groupIndex].items.firstIndex(where: { $0.id == itemId }) {
                groups[groupIndex].items[itemIndex].customLabel = label
                save()
                break
            }
        }
    }
    
    // MARK: - Migration
    
    private func performMigration() {
        // Initialize default groups if empty
        if groups.isEmpty {
            groups = Group.createDefaultGroups()
            
            // Migrate existing items to Main group
            if !items.isEmpty {
                groups[0].items = items
            }
            
            // Set current group to Main
            currentGroupID = groups[0].id
        }
        
        // Initialize default rules if empty
        if rules.isEmpty {
            let imagesGroup = groups.first { $0.name == "Images" }
            let docsGroup = groups.first { $0.name == "Docs" }
            let screenshotsGroup = groups.first { $0.name == "Screenshots" }
            
            if let imagesID = imagesGroup?.id,
               let docsID = docsGroup?.id,
               let screenshotsID = screenshotsGroup?.id {
                rules = AutoRule.createDefaultRules(
                    imagesGroupID: imagesID,
                    docsGroupID: docsID,
                    screenshotsGroupID: screenshotsID
                )
            }
        }
        
        // Set current group if not set
        if currentGroupID == nil {
            currentGroupID = groups.first?.id
        }
    }
    
    // MARK: - Group Management
    
    var currentGroup: Group? {
        guard let currentGroupID = currentGroupID else { return groups.first }
        return groups.first { $0.id == currentGroupID }
    }
    
    func addItemToGroup(_ item: QuickItem, groupID: UUID) -> Bool {
        guard let groupIndex = groups.firstIndex(where: { $0.id == groupID }) else {
            return false
        }
        
        let success = groups[groupIndex].addItem(item)
        if success {
            save()
        }
        return success
    }
    
    func removeItemFromGroup(_ item: QuickItem, groupID: UUID) {
        guard let groupIndex = groups.firstIndex(where: { $0.id == groupID }) else {
            return
        }
        
        groups[groupIndex].removeItem(item)
        selectedItems.remove(item.id)
        save()
    }
    
    func moveItemBetweenGroups(_ item: QuickItem, fromGroupID: UUID, toGroupID: UUID) {
        removeItemFromGroup(item, groupID: fromGroupID)
        _ = addItemToGroup(item, groupID: toGroupID)
    }
    
    // MARK: - Watch Folder Management
    
    func addWatchedFolder(_ folder: WatchedFolder) {
        watchedFolders.append(folder)
        save()
        
        // Restart folder watching
        WatchFoldersManager.shared.restartWatching()
    }
    
    func removeWatchedFolder(_ folder: WatchedFolder) {
        watchedFolders.removeAll { $0.id == folder.id }
        save()
        
        // Restart folder watching
        WatchFoldersManager.shared.restartWatching()
    }
    
    func updateWatchedFolder(_ folder: WatchedFolder) {
        if let index = watchedFolders.firstIndex(where: { $0.id == folder.id }) {
            watchedFolders[index] = folder
            save()
            
            // Restart folder watching
            WatchFoldersManager.shared.restartWatching()
        }
    }
    
    // MARK: - Rule Management
    
    func updateRule(_ rule: AutoRule) {
        if let index = rules.firstIndex(where: { $0.id == rule.id }) {
            rules[index] = rule
            save()
        }
    }
    
    func setRuleMoveDestination(_ ruleID: UUID, bookmarkData: Data?) {
        if let index = rules.firstIndex(where: { $0.id == ruleID }) {
            rules[index].moveDestinationBookmark = bookmarkData
            save()
        }
    }
    
    func selectItem(_ item: QuickItem, isCommandPressed: Bool = false, isShiftPressed: Bool = false) {
        if isShiftPressed && !selectedItems.isEmpty {
            // Shift-click: select range
            guard let lastSelectedIndex = items.firstIndex(where: { selectedItems.contains($0.id) }),
                  let currentIndex = items.firstIndex(where: { $0.id == item.id }) else { return }
            
            let range = min(lastSelectedIndex, currentIndex)...max(lastSelectedIndex, currentIndex)
            for index in range {
                selectedItems.insert(items[index].id)
            }
        } else if isCommandPressed {
            // Cmd-click: toggle selection
            if selectedItems.contains(item.id) {
                selectedItems.remove(item.id)
            } else {
                selectedItems.insert(item.id)
            }
        } else {
            // Regular click: single selection
            selectedItems = [item.id]
        }
    }
    
    func clearSelection() {
        selectedItems.removeAll()
    }
    
    // MARK: - Grid Navigation Helpers
    func index(of id: UUID, in items: [QuickItem]) -> Int? {
        return items.firstIndex { $0.id == id }
    }
    
    func neighborIndex(from: Int, direction: GridDirection, columns: Int, count: Int) -> Int {
        guard count > 0 else { return from }
        _ = from / columns
        _ = from % columns
        let maxIndex = count - 1
        switch direction {
        case .left:
            return max(0, from - 1)
        case .right:
            return min(maxIndex, from + 1)
        case .up:
            return max(0, from - columns)
        case .down:
            return min(maxIndex, from + columns)
        case .home:
            return 0
        case .end:
            return maxIndex
        case .pageUp:
            return max(0, from - columns * 3)
        case .pageDown:
            return min(maxIndex, from + columns * 3)
        }
    }
    
    var selectedItemObjects: [QuickItem] {
        return items.filter { selectedItems.contains($0.id) }
    }
    
    func updateItem(_ item: QuickItem) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index] = item
            save()
        }
    }
    
    func completeOnboarding() {
        isFirstLaunch = false
        save()
    }
    
    func setWindowFrame(_ frame: CGRect, for displayID: String) {
        perDisplayFrames[displayID] = DisplayFrame(from: frame)
        lastDisplayID = displayID
        save()
    }
    
    func getWindowFrame(for displayID: String) -> CGRect? {
        return perDisplayFrames[displayID]?.cgRect
    }
    
    func setCustomWindowSize(_ size: CGSize) {
        customWindowSize = size
        save()
    }
    
    // MARK: - Recent Destinations Management
    
    func addRecentDestination(bookmark: Data, name: String) {
        // Generate uniqueID for the folder
        let uniqueID = withSecurityScope(bookmark: bookmark, operation: { url in
            return QuickItem.generateUniqueID(for: url, bookmarkData: nil)
        }) ?? UUID().uuidString
        
        // Remove existing entry with same uniqueID (de-dup)
        recentDestinations.removeAll { $0.uniqueID == uniqueID }
        
        // Add new entry at the beginning
        let destination = RecentDestination(name: name, folderBookmark: bookmark, uniqueID: uniqueID)
        recentDestinations.insert(destination, at: 0)
        
        // Cap at 6 entries
        if recentDestinations.count > 6 {
            recentDestinations = Array(recentDestinations.prefix(6))
        }
        
        save()
    }
    
    func updateRecentDestinationUsage(uniqueID: String) {
        if let index = recentDestinations.firstIndex(where: { $0.uniqueID == uniqueID }) {
            // Update timestamp and move to front
            recentDestinations[index].lastUsedAt = Date()
            let destination = recentDestinations.remove(at: index)
            recentDestinations.insert(destination, at: 0)
            save()
        }
    }
    
    func fetchRecentDestinationsSorted() -> [RecentDestination] {
        return recentDestinations.sorted { $0.lastUsedAt > $1.lastUsedAt }
    }
    
    func saveConfiguration() {
        save()
    }
    
    private func save() {
        Persistence.shared.saveConfigThrottled()
    }
    
    // MARK: - First-run reset
    func resetFirstRunFlags() {
        firstRunChecklistDismissed = false
        didFirstRunLiveDownloads = false
        didFirstRunCmdK = false
        didFirstRunHotkeys = false
        smartSuggestionsDismissed = false
        save()
    }

    // MARK: - Recents helpers
    func upsertRecent(url: URL, kind: RecentEntry.Kind, bookmark: Data) {
        // Reflect into Spotlight index (update or add)
        if let idx = recents.firstIndex(where: { withSecurityScope(bookmark: $0.bookmarkData, operation: { $0 }) == url }) {
            NotificationCenter.default.post(name: .spotlightApplyChange, object: recents[idx], userInfo: ["action": "update"]) 
        }
        let name: String
        if let values = try? url.resourceValues(forKeys: [.localizedNameKey]), let loc = values.localizedName {
            name = loc
        } else {
            name = url.lastPathComponent
        }
        if let idx = recents.firstIndex(where: { BookmarkStore.shared.compare($0.bookmarkData, with: bookmark) }) {
            recents[idx].lastOpenedAt = Date()
            recents[idx].displayName = name
            NotificationCenter.default.post(name: .spotlightApplyChange, object: recents[idx], userInfo: ["action": "update"]) 
        } else {
            let newEntry = RecentEntry(bookmarkData: bookmark, displayName: name, kind: kind, lastOpenedAt: Date())
            recents.insert(newEntry, at: 0)
            NotificationCenter.default.post(name: .spotlightApplyChange, object: newEntry, userInfo: ["action": "add"]) 
        }
        if recents.count > 12 { recents.removeLast(recents.count - 12) }
        save()
    }

    func removeRecent(id: UUID) {
        if let r = recents.first(where: { $0.id == id }) {
            NotificationCenter.default.post(name: .spotlightApplyChange, object: r, userInfo: ["action": "remove"]) 
        }
        recents.removeAll { $0.id == id }
        save()
    }
}