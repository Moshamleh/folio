import SwiftUI
import UniformTypeIdentifiers

struct PreferencesView: View {
    @EnvironmentObject var appConfig: AppConfig
    @StateObject private var licenseManager = LicenseManager.shared
    @StateObject private var updateManager = UpdateManager.shared
    @StateObject private var crashReportingService = CrashReportingService.shared
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab = 0
    @State private var syncEnabled = false
    @State private var iCloudStatus: String = "Checking…"
    @State private var showSyncUpsell: Bool = false
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Preferences")
                    .font(.title2)
                    .fontWeight(.semibold)
                
                // Minimal status pill (Apple-like subtle)
                SwiftUI.Group {
                    if LicenseManager.shared.isPro { ProBadge(text: "Pro") }
                    else if LicenseManager.shared.isProEffective { ProBadge(text: "Trial") }
                }
                
                Spacer()
                
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 12)
            
            Divider()
            
            // Sidebar-style sections
            HStack(spacing: 0) {
                List(selection: $selectedTab) {
                    Section("") {
                        HStack { Label("General", systemImage: "gear"); Spacer() }.tag(0)
                        HStack { Label("Appearance", systemImage: "paintbrush"); Spacer() }.tag(1)
                        HStack { Label("Shortcuts", systemImage: "keyboard"); Spacer() }.tag(2)
                            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("QF_PreferencesShowShortcuts"))) { _ in
                                selectedTab = 2
                            }
                        HStack { Label("Folders & Rules", systemImage: "folder"); Spacer() }.tag(3)
                        HStack { Label("Sync", systemImage: "icloud"); Spacer(); if licenseManager.isProEffective { ProBadge(text: "Pro") } }.tag(4)
                        HStack { Label("Updates", systemImage: "arrow.triangle.2.circlepath"); Spacer() }.tag(5)
                        HStack { Label("License", systemImage: "crown"); Spacer(); if licenseManager.isPro { ProBadge(text: "Pro") } else if licenseManager.isProEffective { ProBadge(text: "Trial") } }.tag(6)
                        HStack { Label("Advanced", systemImage: "wrench"); Spacer() }.tag(7)
                    }
                }
                .listStyle(.sidebar)
                .frame(width: 200)
                
                Divider()
                
                // Content
                ZStack {
                    switch selectedTab {
                    case 0: ScrollView { generalTab }
                    case 1: ScrollView { appearanceTab }
                    case 2: ScrollView { shortcutsTab }
                    case 3: ScrollView { foldersRulesTab }
                    case 4: ScrollView { syncTab }
                    case 5: ScrollView { updatesTab }
                    case 6: ScrollView { licenseTab }
                    default: ScrollView { advancedTab }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .onAppear {
                // Bind debug-sync toggle state if needed
                syncEnabled = SyncLite.shared.isOn
            }
        }
        .frame(minWidth: 740, idealWidth: 820, maxWidth: 980, minHeight: 520, idealHeight: 600, maxHeight: 760)
        .background(.regularMaterial)
        .onReceive(NotificationCenter.default.publisher(for: .licenseChanged)) { _ in
            // Refresh view when license/trial flips
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("QF_ShowInlineProUpsell_Sync"))) { _ in
            showSyncUpsell = true
        }
        .onAppear {
            if !LicenseManager.shared.isProEffective { showSyncUpsell = true }
        }
    }
    
    // Subtle pill badge used in header and sidebar
    private struct ProBadge: View {
        let text: String
        var body: some View {
            Text(text)
                .font(.caption2.weight(.semibold))
                .foregroundColor(text == "Pro" ? .yellow : .blue)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.ultraThinMaterial, in: Capsule())
        }
    }
    
    private var syncTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Sync")
                .font(.headline)
            Text("Syncs pin names, paths & hotkeys. No files or content are ever uploaded.")
                .font(.caption)
                .foregroundColor(.secondary)

            HStack(alignment: .center, spacing: 8) {
                Toggle("iCloud Sync (metadata only)", isOn: Binding(
                    get: { SyncLite.shared.isOn },
                    set: { newVal in
                        if LicenseManager.shared.isProEffective {
                            SyncLite.shared.setEnabled(newVal)
                        } else {
                            // Gentle inline Pro upsell: no modal
                            NotificationCenter.default.post(name: Notification.Name("QF_ShowInlineProUpsell_Sync"), object: nil)
                        }
                    }
                ))
                .disabled(FileManager.default.ubiquityIdentityToken == nil)
                if !LicenseManager.shared.isProEffective {
                    Image(systemName: "lock.fill").font(.caption).foregroundColor(.secondary)
                }
            }

            HStack(spacing: 8) {
                SyncLiteStatusView()
            }

            // Inline Pro upsell (gentle, no modal)
            if showSyncUpsell && !LicenseManager.shared.isProEffective {
                HStack(spacing: 10) {
                    Image(systemName: "crown.fill").foregroundColor(.yellow)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sync across Macs")
                            .font(.subheadline.weight(.semibold))
                        Text("Unlock cloud sync, themes, and more with a free trial.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Start Trial") {
                        LicenseManager.shared.startTrial { _ in }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(10)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
            }

            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 20)
    }

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 24) {
            // General behaviors
            VStack(alignment: .leading, spacing: 8) {
                Text("General")
                    .font(.headline)
                Toggle("Hide on deactivate", isOn: $appConfig.hideOnDeactivate)
                Toggle("Show near status bar", isOn: $appConfig.showNearStatusItem)
                Toggle("Remember position per display", isOn: $appConfig.rememberPositionPerDisplay)
                Toggle("Show on all Spaces", isOn: $appConfig.showOnAllSpaces)
                HStack {
                    Toggle("Launch at login", isOn: Binding(
                        get: { appConfig.launchAtLogin },
                        set: { newVal in
                            appConfig.launchAtLogin = newVal
                            if !LaunchAtLoginService.shared.setEnabled(newVal) {
                                appConfig.launchAtLogin = false
                                NotificationCenter.default.post(name: NSNotification.Name("ShowToast"), object: nil, userInfo: ["message": "Couldn't enable Launch at Login."])
                            }
                        }
                    ))
                    .disabled(!licenseManager.status.isPro)
                    if !licenseManager.status.isPro {
                        Image(systemName: "lock.fill").font(.caption).foregroundColor(.secondary)
                    }
                }
                Toggle("Show Downloads in menu", isOn: $appConfig.showDownloadsInMenu)
                Toggle("Pin items on drop", isOn: $appConfig.pinOnDrop)
                Toggle("Open items inside Folio (Quick Look)", isOn: $appConfig.openInsideFolioQuickLook)
                    .help("Hold Option to invert behavior for a single click.")
            }
            // Onboarding
            VStack(alignment: .leading, spacing: 8) {
                Text("Onboarding")
                    .font(.headline)
                HStack(spacing: 8) {
                    Button("Run Onboarding Again…") {
                        NotificationCenter.default.post(name: .showPreferences, object: nil) // close prefs if needed
                        // show onboarding from main window context
                        NotificationCenter.default.post(name: Notification.Name("QF_RunOnboarding"), object: nil)
                    }
                    .buttonStyle(.bordered)
                    
                    Button("Reset first-run tips") {
                        AppConfig.shared.resetFirstRunFlags()
                        InfoHUDCenter.success("First-run tips reset")
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 16)
    }
    
    private var appearanceTab: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Theme")
                    .font(.headline)
                Picker("Theme", selection: $appConfig.theme) {
                    ForEach(AppTheme.availableThemes, id: \.self) { theme in
                        Text(theme.displayName).tag(theme)
                    }
                }
                .pickerStyle(.segmented)

                if !licenseManager.isPro {
                    HStack(spacing: 8) {
                        Image(systemName: "crown.fill").foregroundColor(.yellow)
                        Text("Unlock folder colors, smart rules, and more with Pro.")
                        Spacer()
                        Button("Upgrade") {
                            CrashReportingService.shared.reportEvent("upgrade_modal_shown", metadata: ["source": "preferences/appearance"])
                            NotificationCenter.default.post(name: Notification.Name("QF_ShowUpgradeModal"), object: nil)
                        }
                            .buttonStyle(.borderedProminent)
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Grid")
                    .font(.headline)
                HStack {
                    Text("Density")
                    Picker("Grid Density", selection: $appConfig.gridDensity) {
                        Text("Compact").tag(AppConfig.GridDensity.compact)
                        Text("Comfortable").tag(AppConfig.GridDensity.comfortable)
                        Text("Spacious").tag(AppConfig.GridDensity.spacious)
                    }
                    .pickerStyle(.segmented)
                }
                HStack(spacing: 10) {
                    Text("Spacing")
                        .frame(width: 60, alignment: .leading)
                    Slider(value: $appConfig.gridSpacingValue, in: 0...100)
                    Text(String(format: "%d", Int(appConfig.gridSpacingValue)))
                        .frame(width: 36, alignment: .trailing)
                        .foregroundColor(.secondary)
                }
                .help("Advanced: fine-tune tile size and spacing")
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 16)
    }
    
    private var shortcutsTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Shortcuts")
                .font(.headline)
            VStack(alignment: .leading, spacing: 6) {
                Text("⌘0  Show QuickFolder")
                Text("⌘N  New File…")
                Text("⌘O  Open…")
                Text("⌘F  Focus Search")
                Text("Space  Quick Look")
                Text("⌥1…⌥9  Open pinned folders (configurable)")
            }
            .font(.body)
            .foregroundColor(.secondary)
            HStack(spacing: 12) {
                if !HotkeyManager.shared.isReceivingEvents {
                    Button("Open Accessibility Settings") {
                        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Library/PreferencePanes/UniversalAccess.prefPane"))
                    }
                    .buttonStyle(.bordered)
                    .help("Enable QuickFolder in Accessibility to allow global hotkeys")
                }
                Button("Learn more") {
                    // open onboarding sheet path via notification
                    NotificationCenter.default.post(name: Notification.Name("QF_ShowOnboardingShortcuts"), object: nil)
                }
            }
            // Command Palette hint
            HStack(spacing: 6) {
                Text("Tip:").bold()
                Text("Press ")
                Text("⌘K")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(.thickMaterial, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary, lineWidth: 1))
                    .accessibilityHidden(true)
                Text(" to search or type a command.")
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Tip: Press Command K to search or type a command")
            .font(.footnote)
            .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 16)
    }
    
    private var foldersRulesTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Watched Folders
            WatchPreferencesView()
                .frame(maxHeight: 200)
            Divider()
            // Rules
            VStack(alignment: .leading, spacing: 8) {
                Text("Rules")
                    .font(.headline)
                Text("Auto-add files to groups based on simple matching rules.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Button("Edit Rules…") {
                    // Reuse existing UI
                    NotificationCenter.default.post(name: Notification.Name("QF_ShowRulesEditor"), object: nil)
                }
                .buttonStyle(.bordered)
                Button("Test rule on a file…") {
                    let panel = NSOpenPanel()
                    panel.canChooseFiles = true
                    panel.canChooseDirectories = false
                    panel.allowsMultipleSelection = false
                    if panel.runModal() == .OK, let url = panel.url {
                        // Simulate a rule test without moving files by checking which rule would match
                        let utType = try? url.resourceValues(forKeys: [.typeIdentifierKey]).typeIdentifier.flatMap(UTType.init)
                        if let rule = RulesEngine.shared.performDryRun(url: url, utType: utType) {
                            InfoHUDCenter.info("Rule matched: \(rule.name)")
                        } else {
                            InfoHUDCenter.info("No rule matched for \(url.lastPathComponent)")
                        }
                    }
                }
                .buttonStyle(.bordered)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 20)
    }
    
    private func rebindDownloads() {
        let panel = NSOpenPanel()
        panel.title = "Select Downloads Folder"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        panel.begin { (resp: NSApplication.ModalResponse) in
            guard resp == .OK, let url = panel.url else { return }
            if let bookmark = BookmarkStore.shared.createBookmark(for: url) {
                appConfig.downloadsBookmark = bookmark
                appConfig.saveConfiguration()
            }
        }
    }
    
    private var advancedTab: some View {
        VStack(alignment: .leading, spacing: 24) {
            // Configuration Export/Import
            VStack(alignment: .leading, spacing: 8) {
                Text("Configuration")
                    .font(.headline)
                
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Export your QuickFolder configuration")
                        Text("Includes settings, groups, and item references")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                    
                    Spacer()
                    
                    Button("Export Configuration…") {
                        ConfigurationManager.shared.saveConfigurationToFile()
                    }
                    .buttonStyle(.bordered)
                }
                
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Import a QuickFolder configuration")
                        Text("You'll be prompted to locate moved files")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                    
                    Spacer()
                    
                    Button("Import Configuration…") {
                        ConfigurationManager.shared.importConfigurationFromFile()
                    }
                    .buttonStyle(.bordered)
                }
            }
            
            // ZSRP (Debug)
            #if DEBUG
            VStack(alignment: .leading, spacing: 8) {
                Text("Zero-Sync Rebind (ZSRP)")
                    .font(.headline)
                Toggle("Enable Zero-Sync Rebind (ZSRP)", isOn: $appConfig.experimentalZSRP)
                    .help("Computes a privacy-preserving folder signature and suggests a local match. No paths or filenames are synced.")
                Toggle("Log ZSRP diagnostics (Debug only)", isOn: $appConfig.debugLogZSRP)
                    .help("Writes anonymized diagnostics via OSLog. No raw paths or filenames are logged.")
                Text("Debug panel shows dirsig sizes, decision type, and timings.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            #endif
            
            // Sync (Pro)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("Sync")
                        .font(.headline)
                    if !licenseManager.isPro {
                        Label("Pro", systemImage: "crown.fill").foregroundColor(.secondary)
                    }
                }
                
                ZStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("Enable Cloud Sync", isOn: Binding(
                            get: { syncEnabled },
                            set: { newVal in
                                if licenseManager.isProEffective {
                                    syncEnabled = newVal
                                } else {
                                    CrashReportingService.shared.reportEvent("upgrade_modal_shown", metadata: ["source": "preferences/sync_toggle"])
                                    NotificationCenter.default.post(name: Notification.Name("QF_ShowUpgradeModal"), object: nil)
                                }
                            }
                        ))
                        .disabled(!licenseManager.isPro)
                        HStack(spacing: 12) {
                            Button("Sign in…") {}
                                .disabled(true)
                            Button("Manage Account") {}
                                .disabled(true)
                        }
                    }
                    .opacity(licenseManager.isProEffective ? 1.0 : 0.4)
                    
                    if !LicenseManager.shared.isProEffective {
                        InlineProUpsell(
                            title: "Sync requires Pro",
                            subtitle: "Keep shortcuts & settings in sync across your Macs.",
                            buttonTitle: "Start Trial",
                            secondaryTitle: "Upgrade",
                            onPrimary: { LicenseManager.shared.startTrial { _ in } },
                            onSecondary: {
                                CrashReportingService.shared.reportEvent("upgrade_modal_shown", metadata: ["source": "preferences/inline_upsell_sync"])
                                NotificationCenter.default.post(name: Notification.Name("QF_ShowUpgradeModal"), object: nil)
                            }
                        )
                    }
                }
            }
            
            // Cache Management
            VStack(alignment: .leading, spacing: 8) {
                Text("Cache Management")
                    .font(.headline)
                
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Thumbnail cache improves performance")
                        Text("Cache is automatically cleaned up after 30 days")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                    
                    Spacer()
                    
                    Button("Clear Cache") {
                        ThumbnailCache.shared.clearCache()
                    }
                    .buttonStyle(.bordered)
                }
            }
            
            // Debug Information
            VStack(alignment: .leading, spacing: 8) {
                Text("Debug Information")
                    .font(.headline)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("App Version: \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")")
                    Text("Build: \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown")")
                    Text("macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)")
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }
            
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 16)
    }
    
    private var privacyTab: some View {
        VStack(alignment: .leading, spacing: 24) {
            // Crash Reporting
            VStack(alignment: .leading, spacing: 8) {
                Text("Crash Reporting")
                    .font(.headline)
                
                Toggle("Send crash reports to help improve QuickFolder", isOn: $crashReportingService.isEnabled)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("• No personal information is collected")
                    Text("• Only technical crash data is sent")
                    Text("• Helps us fix bugs and improve stability")
                    Text("• You can disable this at any time")
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }
            
            // Data Collection
            VStack(alignment: .leading, spacing: 8) {
                Text("Data Collection")
                    .font(.headline)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("QuickFolder respects your privacy:")
                    Text("• File contents are never accessed or transmitted")
                    Text("• Only file paths and metadata are stored locally")
                    Text("• No analytics or tracking beyond crash reports")
                    Text("• All data stays on your device")
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }
            
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 20)
    }
    
    private var licenseTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("License").font(.headline)
                Spacer()
                if licenseManager.isPro {
                    Label("Pro", systemImage: "crown.fill").foregroundColor(.yellow)
                } else {
                    Label("Free", systemImage: "lock.fill").foregroundColor(.secondary)
                    Button("Start free 7‑day trial") { licenseManager.startTrialIfNeeded() }
                        .buttonStyle(.borderedProminent)
                        .font(.caption)
                }
            }
            Text(licenseManager.isPro ? "Thanks for supporting QuickFolder!" : (licenseManager.isProEffective ? "You're on a free trial. Enjoy the Pro features!" : "You're on the Free plan. Upgrade to unlock more."))
                .foregroundColor(.secondary)
            HStack(spacing: 12) {
                Button("Go Pro…") {
                    CrashReportingService.shared.reportEvent("upgrade_modal_shown", metadata: ["source": "preferences/license_tab"])
                    NotificationCenter.default.post(name: Notification.Name("QF_ShowUpgradeModal"), object: nil)
                }
                .buttonStyle(.borderedProminent)
                if licenseManager.isPro {
                    Button("Deactivate") { LicenseManager.shared.clearLicense(); UserDefaults.standard.set(false, forKey: "license.isPro"); LicenseManager.shared.updateStatus() }
                        .buttonStyle(.bordered)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 16)
    }
    
    private var updatesTab: some View {
        VStack(alignment: .leading, spacing: 24) {
            // Update Settings
            VStack(alignment: .leading, spacing: 8) {
                Text("Automatic Updates")
                    .font(.headline)
                
                Toggle("Automatically install updates", isOn: $updateManager.automaticallyDownloadsUpdates)
                    .onChange(of: updateManager.automaticallyDownloadsUpdates) { _ in
                        updateManager.saveUpdatePreferences()
                    }
                
                Text("QuickFolder will check for updates in the background and install them automatically. You'll be notified when updates are available.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            // Manual Check
            VStack(alignment: .leading, spacing: 8) {
                Text("Manual Check")
                    .font(.headline)
                
                Button("Check for Updates Now") {
                    updateManager.checkForUpdates()
                }
                .buttonStyle(.bordered)
                .disabled(!updateManager.canCheckForUpdates)
                
                if !updateManager.canCheckForUpdates {
                    Text("Update check in progress or not available")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            // Update Info
            VStack(alignment: .leading, spacing: 8) {
                Text("About Updates")
                    .font(.headline)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("• Updates are cryptographically signed for security")
                    Text("• Your preferences and data are preserved during updates")
                    Text("• Updates install in the background without interrupting your work")
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }
            
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 16)
    }
}