import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject var appConfig: AppConfig
    @StateObject private var licenseManager = LicenseManager.shared
    @State private var showPreferences = false
    @State private var showToast = false
    @State private var toastMessage = ""
    @State private var hudModel: Any? = nil
    @State private var panelPulse = false
    @State private var showUpgrade = false
    @State private var windowConfigured = false
    @State private var showDownloadsPopover = false
    @State private var panelWidth: CGFloat = 0
    @FocusState private var searchFocused: Bool
    
    var body: some View {
        VStack(spacing: 0) {
            // Toolbar
            HStack {
                // License status (if trial or free)
                if case .trial(let daysLeft) = licenseManager.status {
                    Button {
                        showPreferences = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "clock.fill")
                                .font(.caption)
                            Text("\(daysLeft)d left")
                                .font(.caption)
                                .fontWeight(.medium)
                        }
                        .foregroundColor(.orange)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.orange.opacity(0.1), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Trial expires in \(daysLeft) day\(daysLeft == 1 ? "" : "s")")
                } else if case .free = licenseManager.status {
                    Button {
                        showPreferences = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "lock.fill")
                                .font(.caption)
                            Text("Free")
                                .font(.caption)
                                .fontWeight(.medium)
                        }
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.secondary.opacity(0.1), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Upgrade to Pro for more features")
                }
                
                Spacer()
                
                // Theme picker
                Picker("Theme", selection: $appConfig.theme) {
                    ForEach(AppTheme.availableThemes, id: \.self) { theme in
                        Text(theme.displayName).tag(theme)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: licenseManager.status.isPro ? min(max(140, panelWidth * 0.18), 220) : min(max(110, panelWidth * 0.15), 160))
                
                Spacer().frame(width: 12)
                
                // Pin toggle
                Button {
                    appConfig.pinned.toggle()
                } label: {
                    Image(systemName: appConfig.pinned ? "pin.fill" : "pin")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(appConfig.pinned ? .accentColor : .secondary)
                }
                .buttonStyle(.plain)
                .help(appConfig.pinned ? "Unpin panel" : "Pin panel above other windows")
                
                Spacer().frame(width: 8)
                
                // Downloads
                Button {
                    if appConfig.downloadsBookmark != nil {
                        showDownloadsPopover = true
                    } else {
                        // Show folder picker if no bookmark set
                        showDownloadsPopover = true
                    }
                    // Optional: Consider messaging "Set Downloads folder" via toast already handled below
                } label: {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(appConfig.downloadsBookmark != nil ? .secondary : .secondary.opacity(0.5))
                }
                .buttonStyle(.plain)
                .help(appConfig.downloadsBookmark != nil ? "Recent Downloads" : "Set Downloads folder")
                .popover(isPresented: $showDownloadsPopover, arrowEdge: .bottom) {
                    VStack(spacing: 12) {
                        Text("Recent Downloads")
                            .font(.headline)
                        if appConfig.downloadsBookmark == nil {
                            Text("Set Downloads folder in Preferences")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        } else {
                            Text("Downloads preview unavailable in this build")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(16)
                    .frame(width: 280, height: 160)
                }
                
                Spacer().frame(width: 8)
                
                // Preferences
                Button {
                    showPreferences = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Preferences")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.clear)
            
            // Group selector (if multiple groups exist)
            if appConfig.groups.count > 1 {
                GroupSelectorView()
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
            
            ZStack(alignment: .top) {
                VStack(spacing: 8) {
                    // Track width to size the search capsule proportionally
                    GeometryReader { proxy in
                        Color.clear
                            .onAppear { panelWidth = proxy.size.width }
                            .onChange(of: proxy.size.width) { newVal in panelWidth = newVal }
                    }
                    .frame(height: 0)
                    
                    // First-run checklist banner
                    if !appConfig.firstRunChecklistDismissed && (!appConfig.didFirstRunLiveDownloads || !appConfig.didFirstRunCmdK || !appConfig.didFirstRunHotkeys) {
                        FirstRunChecklistBanner()
                            .padding(.horizontal, 16)
                            .padding(.top, 8)
                    }
                    
                    // Smart Pin suggestions
                    if !appConfig.smartSuggestionsDismissed {
                        SmartPinSuggestionsView()
                            .padding(.horizontal, 16)
                    }
                    
                    // Start section
                    StartSectionView()
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                    ItemGridView(
                        showToast: $showToast,
                        toastMessage: $toastMessage,
                        panelPulse: $panelPulse
                    )
                }
                
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    TextField("Search files and folders", text: $appConfig.query)
                        .textFieldStyle(.plain)
                        .focused($searchFocused)
                        .onSubmit {
                            CrashReportingService.shared.reportEvent("search_submit", metadata: ["empty": appConfig.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty])
                            NotificationCenter.default.post(name: .focusGrid, object: nil)
                        }
                        .onExitCommand {
                            appConfig.query = ""
                            NotificationCenter.default.post(name: .focusGrid, object: nil)
                        }
                }
                .frame(
                    minWidth: 220,
                    idealWidth: min(320, max(220, panelWidth * 0.35)),
                    maxWidth: min(440, max(260, panelWidth * 0.5))
                )
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.regularMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 4)
                .padding(.top, 6)
                .scaleEffect(searchFocused ? 1.02 : 1.0)
                .opacity(searchFocused ? 1.0 : 0.96)
                .animation(.easeInOut(duration: 0.12), value: searchFocused)
                .overlay(alignment: .trailing) {
                    if !appConfig.query.isEmpty {
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.12)) {
                                appConfig.query = ""
                                NotificationCenter.default.post(name: .focusGrid, object: nil)
                            }
                        }) {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 10)
                        .transition(.opacity)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .focusSearch)) { _ in
                    NSApp.activate(ignoringOtherApps: true)
                    searchFocused = true
                }
                .onReceive(NotificationCenter.default.publisher(for: .focusSearchField)) { _ in
                    NSApp.activate(ignoringOtherApps: true)
                    searchFocused = true
                }
            }
        }
        .themedBackground(appConfig.theme)
        .onAppear {
            // Perf: mark first paint reached for cold start measurement
            PerfHarness.firstPaintReached()
        }
        .scaleEffect(panelPulse ? 1.02 : 1.0)
        .opacity(panelPulse ? 0.94 : 1.0)
        .animation(.easeInOut(duration: 0.12), value: panelPulse)
        .background(
            WindowAccessor { window in
                if !windowConfigured {
                    // Delegate full configuration and capture to WindowConfigurator
                    WindowConfigurator.shared.configureWindow(window, appConfig: appConfig)
                    windowConfigured = true
                }
            }
        )
        .onChange(of: appConfig.pinned) { pinned in
            // Update window level when pin state changes
            if let window = NSApplication.shared.windows.first {
                window.level = pinned ? .floating : .normal
            }
        }
        .sheet(isPresented: $showPreferences) {
            PreferencesView()
                .environmentObject(appConfig)
        }
        .sheet(isPresented: $showUpgrade) {
            UpgradeModalView(source: "notification/opened_preferences")
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ShowToast"))) { notification in
            if let message = notification.userInfo?["message"] as? String {
                toastMessage = message
                hudModel = nil
                showToast = true
            } else if let hud = notification.userInfo?["hud"] {
                hudModel = hud
                if let m = hud as? InfoHUDModel {
                    toastMessage = m.text
                } else if let dict = hud as? [String: Any], let text = dict["text"] as? String {
                    toastMessage = text
                } else {
                    toastMessage = ""
                }
                showToast = true
                // Optional: handle action when HUD button tapped via separate publisher in a fuller implementation
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("QF_ShowUpgradeModal"))) { _ in
            showUpgrade = true
        }
        .overlay(
            alignment: .bottom
        ) {
            // Toast overlay
            if showToast {
                VStack {
                    if let hud = hudModel as? InfoHUDModel {
                        InfoHUD(model: hud) { url in
                            // Special action routing: if action is "Rebind", call the ConfigurationManager trigger
                            if url == URL(fileURLWithPath: "/"), hud.actionTitle == "Rebind" {
                                ConfigurationManager.shared.triggerRebindLastImport()
                            } else {
                                NSWorkspace.shared.activateFileViewerSelecting([url])
                            }
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        Text(toastMessage)
                            .font(.caption)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(.regularMaterial, in: Capsule())
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .padding(.bottom, 12)
            }
        }
        .sheet(isPresented: $showUpgrade) {
            UpgradeModalView()
        }
        .onReceive(NotificationCenter.default.publisher(for: .itemsDropped)) { notification in
            if let userInfo = notification.userInfo,
               let count = userInfo["count"] as? Int {
                triggerPanelPulse()
                
                if count > (16 - appConfig.items.count) {
                    showToastMessage("Limit reached in v0.1 (16 items)")
                }
            }
        }
        .onAppear {
            // Initialize file change monitoring
            _ = FileChangeMonitor.shared
        }
        .onKeyDown { event in
            if event.modifierFlags.contains(.command) && event.keyCode == 3 { // ⌘F
                NSApp.activate(ignoringOtherApps: true)
                NotificationCenter.default.post(name: .focusSearch, object: nil)
                return true
            }
            return false
        }
    }
    
    private func triggerPanelPulse() {
        panelPulse = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            panelPulse = false
        }
    }
    
    private func showToastMessage(_ message: String) {
        toastMessage = message
        withAnimation(.easeInOut(duration: 0.2)) {
            showToast = true
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            withAnimation(.easeInOut(duration: 0.2)) {
                showToast = false
            }
        }
    }
}




extension Notification.Name {
    static let itemsDropped = Notification.Name("itemsDropped")
    static let focusSearch = Notification.Name("focusSearch")
    static let focusGrid = Notification.Name("focusGrid")
    static let licenseChanged = Notification.Name("licenseChanged")
}

