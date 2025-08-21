import SwiftUI
import AppKit
import CoreSpotlight
import UniformTypeIdentifiers

// Temporary inline implementation until SpotlightIndexer.swift is added to project
final class SpotlightIndexer {
    static let shared = SpotlightIndexer()
    private let index = CSSearchableIndex.default()

    // Simple debounce for full reindex
    private var reindexWork: DispatchWorkItem?
    private let debounceInterval: TimeInterval = 0.3
    private var isEnabled = false

    private init() {}

    func enable() {
        guard !isEnabled else { return }
        isEnabled = true
        AppLog.info("SpotlightIndexer: enabling observers")
        // Observe Spotlight apply-change notifications
        NotificationCenter.default.addObserver(forName: .spotlightApplyChange, object: nil, queue: .main) { [weak self] note in
            guard let self else { return }
            let actionStr = (note.userInfo?["action"] as? String) ?? "update"
            let action: ChangeAction = (actionStr == "add" ? .add : actionStr == "remove" ? .remove : .update)
            if let pin = note.object as? QuickItem {
                self.applyChange(pin, action: action)
            } else if let rec = note.object as? RecentEntry {
                self.applyChange(rec, action: action)
            }
        }
        
        // Observe one-shot reindex trigger
        NotificationCenter.default.addObserver(forName: .performSpotlightReindex, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.indexPins(AppConfig.shared.pinnedShortcuts)
            self.indexRecents(AppConfig.shared.recents)
        }
    }

    // MARK: - Public API

    func indexPins(_ pins: [QuickItem]) {
        scheduleReindex {
            let items = pins.compactMap { self.searchableItem(forPin: $0) }
            self.index.indexSearchableItems(items) { err in
                if let err = err { AppLog.error("Spotlight index pins failed: \(err.localizedDescription)") }
            }
        }
    }

    func indexRecents(_ recents: [RecentEntry]) {
        scheduleReindex {
            let items = recents.compactMap { self.searchableItem(forRecent: $0) }
            self.index.indexSearchableItems(items) { err in
                if let err = err { AppLog.error("Spotlight index recents failed: \(err.localizedDescription)") }
            }
        }
    }

    enum ChangeAction { case add, update, remove }

    func applyChange(_ item: Any, action: ChangeAction) {
        switch action {
        case .add, .update:
            if let pin = item as? QuickItem, let searchable = searchableItem(forPin: pin) {
                index.indexSearchableItems([searchable], completionHandler: nil)
            } else if let rec = item as? RecentEntry, let searchable = searchableItem(forRecent: rec) {
                index.indexSearchableItems([searchable], completionHandler: nil)
            }
        case .remove:
            if let pin = item as? QuickItem {
                index.deleteSearchableItems(withIdentifiers: [identifierForPin(pin)])
            } else if let rec = item as? RecentEntry {
                index.deleteSearchableItems(withIdentifiers: [identifierForRecent(rec)])
            }
        }
    }

    // MARK: - Builders

    private func searchableItem(forPin pin: QuickItem) -> CSSearchableItem? {
        guard let url = BookmarkStore.shared.url(for: pin) else { return nil }
        let id = identifierForPin(pin)
        let attr = attributes(name: pin.effectiveDisplayName, url: url, isFolder: url.hasDirectoryPath)
        return CSSearchableItem(uniqueIdentifier: id, domainIdentifier: "pins", attributeSet: attr)
    }

    private func searchableItem(forRecent recent: RecentEntry) -> CSSearchableItem? {
        guard let url = withSecurityScope(bookmark: recent.bookmarkData, operation: { $0 }) else { return nil }
        let id = identifierForRecent(recent)
        let attr = attributes(name: recent.displayName, url: url, isFolder: recent.kind == .folder)
        return CSSearchableItem(uniqueIdentifier: id, domainIdentifier: "recents", attributeSet: attr)
    }

    private func attributes(name: String, url: URL, isFolder: Bool) -> CSSearchableItemAttributeSet {
        let type: UTType = isFolder ? .folder : .data
        let set = CSSearchableItemAttributeSet(contentType: type)
        set.title = "QuickFolder — \(name)"
        set.displayName = name
        set.contentURL = url
        set.kind = "QuickFolder Item"
        // Hint: you can add keywords later
        return set
    }

    private func identifierForPin(_ pin: QuickItem) -> String {
        // Stable identifier: prefix + item.id UUID
        return "pin-\(pin.id.uuidString)"
    }

    private func identifierForRecent(_ r: RecentEntry) -> String {
        return "recent-\(r.id.uuidString)"
    }

    // MARK: - Debounced full reindex

    private func scheduleReindex(_ block: @escaping () -> Void) {
        reindexWork?.cancel()
        let work = DispatchWorkItem(block: block)
        reindexWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + debounceInterval, execute: work)
    }
}

@main
struct FolioApp: App {
    @StateObject private var appConfig = AppConfig.shared
    @StateObject private var persistence = Persistence.shared
    @StateObject private var licenseManager = LicenseManager.shared
    @StateObject private var updateManager = UpdateManager.shared
    @StateObject private var healthMonitor = BookmarkHealthMonitor.shared
    @StateObject private var statusBarManager = StatusBarManager.shared
    @StateObject private var accessibilityService = AccessibilityService.shared
    @State private var showOnboarding = false
    @State private var showPreferences = false
    @Environment(\.openWindow) var openWindow
    
    var body: some Scene {
        WindowGroup {
            EmptyView()
                .onAppear {
                    // Perf: mark cold start begin if enabled
                    PerfHarness.appLaunchBeginIfEnabled()
                    // Ensure activation and explicitly request the main window
                    AppHealthCheck.ensureActivation()
                    openWindow(id: "main")
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultSize(width: 0, height: 0)
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
        .commands {
            CommandGroup(replacing: .newItem) { }
            CommandGroup(replacing: .undoRedo) { }
            CommandGroup(replacing: .pasteboard) { }
            #if DEBUG
            CommandMenu("Debug") {
                Button("Register Services Now") {
                    NSUpdateDynamicServices()
                    AppLog.info("Debug: NSUpdateDynamicServices() invoked from menu")
                }
            }
            #endif
        }
        
        Window("Folio", id: "main") {
            ContentView()
                .environmentObject(appConfig)
                .environmentObject(persistence)
                .environmentObject(licenseManager)
                .environmentObject(accessibilityService)
                .onAppear {
                    // Start trial on first launch (keep on main)
                    licenseManager.startTrialIfNeeded()

                    // Heartbeat + activation and dump
                    #if DEBUG
                    AppLog.info("App launched (heartbeat)")
                    #endif
                    AppHealthCheck.ensureActivation()
                    AppHealthCheck.dumpWindows("onAppear start")
                    // Always attempt to show the main window on app launch
                    if let w = AppWindowProvider.mainWindow {
                        if w.isMiniaturized { w.deminiaturize(nil) }
                        if w.isVisible { w.makeKey(); w.orderFrontRegardless() }
                        else { w.makeKeyAndOrderFront(nil) }
                    } else {
                        // Explicitly request the SwiftUI window by id (ensures NSWindow creation)
                        openWindow(id: "main")
                        // If capture hasn't happened yet, schedule a show after first run loop
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                            if let w2 = AppWindowProvider.mainWindow {
                                if w2.isMiniaturized { w2.deminiaturize(nil) }
                                w2.makeKeyAndOrderFront(nil)
                                AppHealthCheck.dumpWindows("onAppear deferred show")
                            } else {
                                AppLog.error("Still no mainWindow after defer")
                                AppHealthCheck.dumpWindows("onAppear no window")
                            }
                        }
                    }

                    // Defer non-critical work until after first render for snappier startup
                    DispatchQueue.main.async {
                        // Spotlight indexing: enable observers, then trigger reindex
                        SpotlightIndexer.shared.enable()
                        NotificationCenter.default.post(name: .performSpotlightReindex, object: nil)
                        // Initialize health monitoring
                        healthMonitor.performHealthCheck()

                        // Setup folder watching
                        setupFolderWatching()

                        // Setup toast notifications
                        setupToastNotifications()
                        
                        // Example: show successful launch toast
                        InfoHUDCenter.success("Folio is ready")

                        // Start global hotkeys (works when app not frontmost)
                        // Start global hotkeys (works when app not frontmost)
                        HotkeyManager.shared.start()
                        
                        // Wire Services provider on launch (dynamic lookup to avoid build-time coupling)
                        registerServicesProvider()
                        if appConfig.isFirstLaunch {
                            NSUpdateDynamicServices() // First launch: ensure Services registration is visible
                        }

                        // Start iCloud Sync Lite (metadata-only)
                        SyncLite.shared.enable(containerID: "iCloud.com.grm.quickfolder")
                        
                        #if DEBUG
                        // Self-check in debug: confirm provider responds and NSServices exists in Info.plist
                        let providerStatus = servicesProviderDiagnostics()
                        let plistHasServices = Bundle.main.object(forInfoDictionaryKey: "NSServices") != nil
                        AppLog.info("Services debug: providerOk=\(providerStatus) plistHasServices=\(plistHasServices)")
                        #endif

                        #if DEBUG
                        if UserDefaults.standard.bool(forKey: "enableDiagnostics") {
                            AppLog.info("App launched and diagnostics active")
                        }
                        #endif

                        if !appConfig.onboardingCompleted {
                            showOnboarding = true
                        }
                    }
                }
                .sheet(isPresented: $showOnboarding) {
                    OnboardingView(isPresented: $showOnboarding)
                        .environmentObject(appConfig)
                }

                .sheet(isPresented: $showPreferences) {
                    PreferencesView()
                        .environmentObject(appConfig)
                        .environmentObject(licenseManager)
                        .environmentObject(updateManager)
                }
                .onReceive(NotificationCenter.default.publisher(for: .showPreferences)) { _ in
                    showPreferences = true
                }

                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
                    if appConfig.hideOnDeactivate {
                        if let w = AppWindowProvider.mainWindow {
                            w.orderOut(nil)
                            StatusBarManager.shared.isVisible = false
                        }
                    }
                }
        }
        .windowResizability(.contentSize)
        .defaultSize(width: appConfig.windowSize.width, height: appConfig.windowSize.height)
        .commands {
            CommandGroup(replacing: .newItem) { }
            CommandGroup(replacing: .undoRedo) { }
            CommandGroup(replacing: .pasteboard) { }
            CommandGroup(replacing: .help) { }
            
            // Add Folio menu with updates
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    updateManager.checkForUpdates()
                }
                .disabled(!updateManager.canCheckForUpdates)
                
                Divider()
            }

            // File-style command menu
            CommandMenu("File") {
                Button("Export Configuration…") { ConfigurationManager.shared.saveConfigurationToFile() }
                Button("Import Configuration…") { ConfigurationManager.shared.importConfigurationFromFile() }
                Button("Rebind Bookmarks on This Mac") {
                    // Kick off rebind using current items as a convenience
                    let app = AppConfig.shared
                    var portable: [ConfigExport.PortableItem] = []
                    for g in app.groups {
                        for it in g.items { if let p = ConfigExport.PortableItem.fromQuickItem(it, groupID: g.id) { portable.append(p) } }
                    }
                    for it in app.pinnedShortcuts { if let p = ConfigExport.PortableItem.fromQuickItem(it, groupID: nil) { portable.append(p) } }
                    BookmarkRebinder.shared.rebind(portableItems: portable) { p, item in
                        if let gid = p.groupID, let idx = app.groups.firstIndex(where: { $0.id == gid }) {
                            if !app.groups[idx].items.contains(where: { $0.bookmarkHash == item.bookmarkHash || $0.uniqueID == item.uniqueID }) {
                                app.groups[idx].items.append(item)
                            }
                        } else {
                            if !app.pinnedShortcuts.contains(where: { $0.bookmarkHash == item.bookmarkHash || $0.uniqueID == item.uniqueID }) {
                                app.pinnedShortcuts.append(item)
                            }
                        }
                    }
                }
            }

            // Core app commands
            CommandMenu("Folio") {
                Button("Show Folio") { StatusBarManager.shared.toggleMainWindow() }
                    .keyboardShortcut("0", modifiers: [.command])
                Button("Focus Search") {
                    NotificationCenter.default.post(name: .focusSearchField, object: nil)
                    NotificationCenter.default.post(name: .focusSearch, object: nil)
                }
                .keyboardShortcut("f", modifiers: [.command])
                Button("New File…") { StatusBarManager.shared.newFileAction() }
                    .keyboardShortcut("n", modifiers: [.command])
                Button("Open…") { StatusBarManager.shared.openDialog() }
                    .keyboardShortcut("o", modifiers: [.command])
                Divider()
                Button("Preferences…") { NotificationCenter.default.post(name: .showPreferences, object: nil) }
                    .keyboardShortcut(",", modifiers: [.command])
            }
        }
    }
    
    // MARK: - Services provider registration
    private func registerServicesProvider() {
        // Resolve NSServicesProvider by name at runtime to avoid compile-time coupling
        if let cls = NSClassFromString("NSServicesProvider") as? NSObject.Type {
            let sel = NSSelectorFromString("sendToQuickFolder:userData:error:")
            if cls.instancesRespond(to: sel) {
                NSApp.servicesProvider = cls.init()
            } else {
                AppLog.error("Services provider present but selector missing")
            }
        } else {
            AppLog.info("NSServicesProvider not found at runtime; services disabled")
        }
    }
    
    #if DEBUG
    private func servicesProviderDiagnostics() -> Bool {
        if let cls = NSClassFromString("NSServicesProvider") as? NSObject.Type {
            let sel = NSSelectorFromString("sendToQuickFolder:userData:error:")
            return cls.instancesRespond(to: sel)
        }
        return false
    }
    #endif
    
    private func setupFolderWatching() {
        // Start watching folders on app launch
        WatchFoldersManager.shared.startWatching()
        
        // Test the system (remove in production)
        #if DEBUG
        WatchFoldersManager.shared.testWatchSystem()
        #endif
    }
    
    private func setupToastNotifications() {
        // Listen for toast notifications from rules engine
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("ShowToast"),
            object: nil,
            queue: .main
        ) { notification in
            if let message = notification.userInfo?["message"] as? String {
                // This would integrate with your existing toast system
                AppLog.info("Toast: \(message)")
            }
        }
    }
}