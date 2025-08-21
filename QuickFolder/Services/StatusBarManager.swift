import AppKit
import SwiftUI
import Combine

class StatusBarManager: NSObject, ObservableObject, NSMenuDelegate {
    static let shared = StatusBarManager()
    
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    @Published var isVisible = false
    private var cancellables: Set<AnyCancellable> = []
    private var rebuildDebounceWorkItem: DispatchWorkItem?
    
    override init() {
        super.init()
        setupStatusItem()
        setupObservers()
    }
    
    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        
        guard let statusItem = statusItem else { return }
        
        // Set up the button
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "folder.fill", accessibilityDescription: "Folio")
            button.image?.size = NSSize(width: 16, height: 16)
            button.image?.isTemplate = true
            
            // Left click toggles the main window; right click opens menu
            button.action = #selector(statusItemClicked(_:))
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            
            // Accessibility
            button.toolTip = "Folio — Click to toggle main window"
            button.setAccessibilityLabel("Folio")
            button.setAccessibilityRole(.button)
            button.setAccessibilityHelp("Click to show or hide Folio main window")
        }
    }
    
    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { return }
        
        if event.type == .rightMouseUp {
            showContextMenu()
        } else {
            toggleMainWindow()
        }
    }
    
    private func showContextMenu() {
        buildAndPopMenu()
    }

    private func setupObservers() {
        let config = AppConfig.shared
        // Live refresh when Downloads toggle changes
        config.$showDownloadsInMenu
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.scheduleRebuild() }
            .store(in: &cancellables)
        // Live refresh when recents change
        config.$recents
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.scheduleRebuild() }
            .store(in: &cancellables)
        // Live refresh when pinnedShortcuts change
        config.$pinnedShortcuts
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.scheduleRebuild() }
            .store(in: &cancellables)
        // React to license changes for crown/upgrade item
        NotificationCenter.default.publisher(for: .licenseChanged)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.scheduleRebuild() }
            .store(in: &cancellables)
    }

    private func scheduleRebuild() {
        // debounce ~100ms to coalesce bursts
        rebuildDebounceWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.rebuildMenu() }
        rebuildDebounceWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: work)
    }

    private func rebuildMenu() {
        AppLog.info("Rebuilding status menu: files=\(AppConfig.shared.recents.filter{ $0.kind == .file }.count), folders=\(AppConfig.shared.recents.filter{ $0.kind == .folder }.count), pinned=\(AppConfig.shared.pinnedShortcuts.count)")
        // No pop or focus changes here; just refresh the backing menu by rebuilding on next open
        // If menu is currently open due to right click, repop to reflect updates
        if NSApp.currentEvent?.type == .rightMouseUp {
            buildAndPopMenu()
        }
    }

    private func buildAndPopMenu() {
        guard let statusItem = statusItem else { return }
        
        let menu = NSMenu()
        menu.delegate = self
        
        // Header with crown if Pro
        let header = NSMenuItem()
        let headerView = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        let label = NSTextField(labelWithString: "Folio")
        label.font = .boldSystemFont(ofSize: 12)
        label.textColor = .secondaryLabelColor
        label.frame = NSRect(x: 10, y: 4, width: 160, height: 16)
        headerView.addSubview(label)
        if LicenseManager.shared.isProEffective {
            let crown = NSImageView(image: NSImage(systemSymbolName: "crown.fill", accessibilityDescription: nil) ?? NSImage())
            crown.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
            crown.contentTintColor = .systemYellow
            crown.frame = NSRect(x: 200, y: 5, width: 14, height: 14)
            headerView.addSubview(crown)
        } else {
            let upgrade = NSButton(title: "Upgrade to Pro…", target: self, action: #selector(upgradeFromMenu))
            upgrade.bezelStyle = .inline
            upgrade.font = .systemFont(ofSize: 12)
            upgrade.frame = NSRect(x: 160, y: 1, width: 120, height: 22)
            headerView.addSubview(upgrade)
        }
        header.view = headerView
        menu.addItem(header)
        menu.addItem(NSMenuItem.separator())
        
        // 1) Show QuickFolder (Cmd+0)
        let showItem = NSMenuItem(
            title: "Show Folio",
            action: #selector(toggleMainWindow),
            keyEquivalent: "0"
        )
        showItem.keyEquivalentModifierMask = [.command]
        showItem.target = self
        menu.addItem(showItem)
        
        // 2) New File… (Cmd+N)
        let newFile = NSMenuItem(title: "New File…", action: #selector(newFileAction), keyEquivalent: "n")
        newFile.keyEquivalentModifierMask = [.command]
        newFile.target = self
        menu.addItem(newFile)
        
        // 3) Open… (Cmd+O)
        let openItem = NSMenuItem(title: "Open…", action: #selector(openDialog), keyEquivalent: "o")
        openItem.keyEquivalentModifierMask = [.command]
        openItem.target = self
        menu.addItem(openItem)
        
        // 4) Recent Files ▶︎ (top 6)
        let recentFilesItem = NSMenuItem(title: "Recent Files", action: nil, keyEquivalent: "")
        recentFilesItem.submenu = buildRecentsSubmenu(kind: .file, limit: 6)
        menu.addItem(recentFilesItem)
        
        // 5) Recent Folders ▶︎ (top 6)
        let recentFoldersItem = NSMenuItem(title: "Recent Folders", action: nil, keyEquivalent: "")
        recentFoldersItem.submenu = buildRecentsSubmenu(kind: .folder, limit: 6)
        menu.addItem(recentFoldersItem)
        
        // 6) Pinned ▶︎
        let pinnedItem = NSMenuItem(title: "Pinned", action: nil, keyEquivalent: "")
        pinnedItem.submenu = buildPinnedSubmenu()
        menu.addItem(pinnedItem)
        
        // ————
        menu.addItem(NSMenuItem.separator())
        
        // 7) Preferences… (Cmd+,)
        let preferencesItem = NSMenuItem(
            title: "Preferences…",
            action: #selector(showPreferences),
            keyEquivalent: ","
        )
        preferencesItem.target = self
        preferencesItem.target = self
        menu.addItem(preferencesItem)
        
        // 8) Show Logs…
        let showLogsItem = NSMenuItem(title: "Show Logs…", action: #selector(showLogs), keyEquivalent: "")
        showLogsItem.target = self
        menu.addItem(showLogsItem)
        
        // 9) Send Feedback…
        let feedbackItem = NSMenuItem(title: "Send Feedback…", action: #selector(sendFeedback), keyEquivalent: "")
        feedbackItem.target = self
        menu.addItem(feedbackItem)
        
        // 10) Quit (Cmd+Q)
        let quitItem = NSMenuItem(
            title: "Quit Folio",
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.keyEquivalentModifierMask = [.command]
        quitItem.target = self
        menu.addItem(quitItem)
        
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }
    
    @objc private func upgradeFromMenu() {
        // Fallback: post the same notification UpgradePresenter would
        NotificationCenter.default.post(name: Notification.Name("QF_ShowUpgradeModal"), object: nil)
    }
    
    func menuWillOpen(_ menu: NSMenu) {
        // Refresh Downloads section at open time
        guard AppConfig.shared.showDownloadsInMenu else { return }
        // Find the Recent Files submenu and rebuild its Downloads section
        if let recentFilesItem = menu.items.first(where: { $0.title == "Recent Files" }),
           let submenu = recentFilesItem.submenu {
            rebuildDownloadsSection(in: submenu)
        }
    }
    
    private func rebuildDownloadsSection(in submenu: NSMenu) {
        // Remove any prior injected "Downloads" header and its following items until next separator
        var remove = false
        var indicesToRemove: [Int] = []
        for (idx, item) in submenu.items.enumerated() {
            if item.isEnabled == false && item.title == "Downloads" {
                remove = true
                indicesToRemove.append(idx)
                continue
            }
            if remove {
                if item.isSeparatorItem { break }
                indicesToRemove.append(idx)
            }
        }
        // Remove in reverse so indices stay valid
        for idx in indicesToRemove.reversed() { submenu.removeItem(at: idx) }
        
        // If Downloads access isn't set, show CTA instead of enumerating
        if AppConfig.shared.downloadsBookmark == nil {
            let header = NSMenuItem(title: "Downloads", action: nil, keyEquivalent: "")
            header.isEnabled = false
            submenu.insertItem(header, at: 0)
            let cta = NSMenuItem(title: "Set Downloads Folder…", action: #selector(setDownloadsFolderFromMenu), keyEquivalent: "")
            cta.target = self
            submenu.insertItem(cta, at: 1)
            submenu.insertItem(NSMenuItem.separator(), at: 2)
            return
        }
        
        // Build fresh top-5
        let items = DownloadsProvider.recent(limit: 5)
        guard !items.isEmpty else { return }
        
        // Insert header and items at top
        let header = NSMenuItem(title: "Downloads", action: nil, keyEquivalent: "")
        header.isEnabled = false
        submenu.insertItem(header, at: 0)
        var insertIndex = 1
        for di in items {
            let mi = NSMenuItem(title: di.displayName, action: #selector(openURLFromDownloads(_:)), keyEquivalent: "")
            mi.representedObject = di.url
            mi.target = self
            submenu.insertItem(mi, at: insertIndex)
            insertIndex += 1
        }
        // trailing separator after injected block for clarity
        submenu.insertItem(NSMenuItem.separator(), at: insertIndex)
    }
    
    @objc private func togglePanelFromMenu() {
        toggleMainWindow()
    }

    // MARK: - Main Window Toggle
    @objc func toggleMainWindow() {
        // Perf: begin panel metric (using helper)
        PerfHarness.panelOpenBegin()
        guard let w = AppWindowProvider.mainWindow else {
            AppLog.error("No mainWindow captured yet")
            AppHealthCheck.ensureActivation()
            AppHealthCheck.dumpWindows("toggle no window")
            return
        }
        AppHealthCheck.ensureActivation()
        ensureOnScreen(w)
        if w.isVisible {
            w.makeKey()
            w.orderFrontRegardless()
        } else {
            // Fade-in animation to avoid flicker
            w.alphaValue = 0.0
            w.makeKeyAndOrderFront(nil)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                w.animator().alphaValue = 1.0
            }
            // Notify for perf measurement when panel becomes visible
            PerfHarness.panelOpenEnd()
            NotificationCenter.default.post(name: .panelShown, object: nil)
        }
        AppHealthCheck.dumpWindows("after toggle")
        isVisible = true
    }
    
    @objc func forceShowDebug() {
        if let w = AppWindowProvider.mainWindow {
            AppHealthCheck.ensureActivation()
            ensureOnScreen(w)
            w.makeKeyAndOrderFront(nil)
            AppHealthCheck.dumpWindows("force show existing")
            return
        }
        // Fallback: create a temporary NSWindow with ContentView()
        let vc = NSHostingController(rootView: ContentView())
        let win = NSWindow(contentViewController: vc)
        win.title = "Folio"
        win.setContentSize(NSSize(width: 640, height: 420))
        AppWindowProvider.mainWindow = win
        AppHealthCheck.ensureActivation()
        ensureOnScreen(win)
        win.makeKeyAndOrderFront(nil)
        AppLog.info("Created TEMP window fallback")
        AppHealthCheck.dumpWindows("force show temp")
    }
    
    // MARK: - Menu building helpers
    private func buildRecentsSubmenu(kind: RecentEntry.Kind, limit: Int) -> NSMenu {
        let submenu = NSMenu()
        let items = AppConfig.shared.recents
            .filter { $0.kind == kind }
            .sorted { $0.lastOpenedAt > $1.lastOpenedAt }
            .prefix(limit)
        if items.isEmpty {
            let empty = NSMenuItem(title: "None", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            submenu.addItem(empty)
        } else {
            for entry in items {
                let title = entry.displayName
                let mi = NSMenuItem(title: title, action: #selector(openRecent(_:)), keyEquivalent: "")
                mi.representedObject = entry
                mi.target = self
                submenu.addItem(mi)
            }
        }
        // Optionally prepend Downloads block if enabled

        return submenu
    }

    private func buildPinnedSubmenu() -> NSMenu {
        let submenu = NSMenu()
        let pinned = AppConfig.shared.pinnedShortcuts
        if pinned.isEmpty {
            let empty = NSMenuItem(title: "None", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            submenu.addItem(empty)
        } else {
            for (index, item) in pinned.enumerated() {
                let title = item.effectiveDisplayName
                let key = index < 9 ? String(index+1) : ""
                let mi = NSMenuItem(title: title, action: #selector(openPinned(_:)), keyEquivalent: key)
                mi.keyEquivalentModifierMask = key.isEmpty ? [] : [.command, .option]
                mi.representedObject = item
                mi.target = self
                submenu.addItem(mi)
            }
            submenu.addItem(.separator())
            let manage = NSMenuItem(title: "Manage Pinned…", action: #selector(focusPanelAndShowPinTip), keyEquivalent: "")
            manage.target = self
            submenu.addItem(manage)
        }
        return submenu
    }

    // MARK: - Actions
    @objc func sendFeedback() {
        let subject = "QuickFolder Feedback".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "QuickFolder%20Feedback"
        if let url = URL(string: "mailto:support@your-domain.com?subject=\(subject)") {
            NSWorkspace.shared.open(url)
        }
    }
    
    @objc func newFileAction() {
        let panel = NSSavePanel()
        panel.title = "New File"
        panel.nameFieldStringValue = "Untitled.txt"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try "".write(to: url, atomically: true, encoding: .utf8)
                openURLAndTrack(url)
                InfoHUDCenter.success("New file created", actionTitle: "Open Containing Folder", actionURL: url.deletingLastPathComponent())
            } catch {
                AppLog.error("Failed to create file: \(error.localizedDescription)")
                InfoHUDCenter.error("Couldn't create file")
            }
        }
    }

    @objc func openDialog() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        if panel.runModal() == .OK {
            panel.urls.forEach { url in
                openURLAndTrack(url)
                InfoHUDCenter.success("Opened", actionTitle: "Reveal in Finder", actionURL: url)
            }
        }
    }

    @objc func openRecent(_ sender: NSMenuItem) {
        guard let entry = sender.representedObject as? RecentEntry else { return }
        openRecentEntry(entry)
    }

    @objc private func openURLFromDownloads(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        // If Downloads is within a security scoped folder, open inside scope
        if let bookmark = AppConfig.shared.downloadsBookmark {
            _ = withSecurityScope(bookmark: bookmark) { _ in
                openURLAndTrack(url)
            }
        } else {
            openURLAndTrack(url)
        }
    }

    @objc private func setDownloadsFolderFromMenu() {
        let panel = NSOpenPanel()
        panel.message = "Select your Downloads folder so Folio can show recent files."
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        if panel.runModal() == .OK, let url = panel.url {
            if let bookmark = BookmarkStore.shared.createBookmark(for: url) {
                let app = AppConfig.shared
                app.downloadsBookmark = bookmark
                app.saveConfiguration()
                scheduleRebuild()
            }
        }
    }

    @objc private func openPinned(_ sender: NSMenuItem) {
        guard let quickItem = sender.representedObject as? QuickItem else { return }
        if let url = BookmarkStore.shared.url(for: quickItem) {
            openURLAndTrack(url)
        }
    }
    
    @objc private func focusPanelAndShowPinTip() {
        // Bring panel to front and show a small toast guiding pin/unpin
        NotificationCenter.default.post(name: .focusGrid, object: nil)
        NotificationCenter.default.post(name: NSNotification.Name("ShowToast"), object: nil, userInfo: ["message": "Tip: Right-click an item to Pin/Unpin"])
    }

    // Local bridge to avoid target-membership issues when adding files
    private func openRecentEntry(_ entry: RecentEntry) {
        _ = withSecurityScope(bookmark: entry.bookmarkData) { url in
            FileOpenRouter.open(url)
            if let b = BookmarkStore.shared.createBookmark(for: url) {
                AppConfig.shared.upsertRecent(url: url, kind: entry.kind, bookmark: b)
            }
        }
    }

    private func openURLAndTrack(_ url: URL) {
        FileOpenRouter.open(url)
        let kind: RecentEntry.Kind = url.hasDirectoryPath ? .folder : .file
        if let b = BookmarkStore.shared.createBookmark(for: url) {
            AppConfig.shared.upsertRecent(url: url, kind: kind, bookmark: b)
        }
    }

    @objc private func switchToMainGroup() {
        // Placeholder for future groups feature
        // For now, just ensure panel is visible
        if !isVisible {
            showPanel()
        }
    }
    
    // MARK: - Help / Logs
    @objc private func showLogs() {
        let fm = FileManager.default
        // Preferred: ~/Library/Logs/QuickFolder/
        let logs1 = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library")
            .appendingPathComponent("Logs")
            .appendingPathComponent("QuickFolder")
        // Fallback: project dist/logs if present
        let logs2 = URL(fileURLWithPath: "/Users/mo/quick folder/dist/logs")
        let home = FileManager.default.homeDirectoryForCurrentUser
        
        let target: URL
        if fm.fileExists(atPath: logs1.path) {
            target = logs1
        } else if fm.fileExists(atPath: logs2.path) {
            target = logs2
        } else {
            target = home
        }
        NSWorkspace.shared.activateFileViewerSelecting([target])
    }
    
    @objc private func showPreferences() {
        // Show preferences window
        NotificationCenter.default.post(name: .showPreferences, object: nil)
    }
    
    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
    
    // MARK: - Panel Management
    
    func togglePanel() {
        if isVisible {
            hidePanel()
        } else {
            showPanel()
        }
    }
    
    func showPanel() {
        guard !isVisible else { return }
        
        // Find the main window
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "main" }) {
            NSApp.activate(ignoringOtherApps: true)
            ensureOnScreen(window)
            window.makeKeyAndOrderFront(nil)
            
            // Position window based on preference
            if AppConfig.shared.showNearStatusItem, let statusItem = statusItem, let button = statusItem.button {
                positionWindow(window, relativeTo: button)
            }
            
            isVisible = true
        }
    }
    
    func hidePanel() {
        guard isVisible else { return }
        
        // Find the main window and hide it
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "main" }) {
            window.orderOut(nil)
            isVisible = false
        }
    }
    
    private func positionWindow(_ window: NSWindow, relativeTo button: NSView) {
        guard let screen = button.window?.screen ?? NSScreen.main else { return }
        
        let buttonFrame = button.convert(button.bounds, to: nil)
        let buttonScreenFrame = button.window?.convertToScreen(buttonFrame) ?? .zero
        
        let windowSize = window.frame.size
        let screenFrame = screen.visibleFrame
        
        // Position below the status bar item, centered horizontally
        var windowOrigin = CGPoint(
            x: buttonScreenFrame.midX - windowSize.width / 2,
            y: buttonScreenFrame.minY - windowSize.height - 8
        )
        
        // Ensure window stays on screen
        windowOrigin.x = max(screenFrame.minX + 8, 
                           min(windowOrigin.x, screenFrame.maxX - windowSize.width - 8))
        windowOrigin.y = max(screenFrame.minY + 8, windowOrigin.y)
        
        window.setFrameOrigin(windowOrigin)
        // Final safety: ensure within visible bounds
        ensureOnScreen(window)
    }
    
    // MARK: - Ensure On Screen Helper (local wrapper to avoid cross-target import issues)
    private func ensureOnScreen(_ window: NSWindow) {
        guard let screen = window.screen ?? NSScreen.main else { return }
        let visible = screen.visibleFrame.insetBy(dx: 16, dy: 16)
        var frame = window.frame
        if !visible.intersects(frame) || frame.width < 200 || frame.height < 200 {
            let size = NSSize(width: max(480, min(frame.width, visible.width)),
                              height: max(360, min(frame.height, visible.height)))
            let origin = NSPoint(x: visible.midX - size.width/2, y: visible.midY - size.height/2)
            frame = NSRect(origin: origin, size: size)
            window.setFrame(frame, display: true, animate: true)
        }
    }
    
    // MARK: - Cleanup
    
    deinit {
        statusItem = nil
    }
}

// MARK: - Notifications

extension Notification.Name {
    static let togglePanel = Notification.Name("togglePanel")
}