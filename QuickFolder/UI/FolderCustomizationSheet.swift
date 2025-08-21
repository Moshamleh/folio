import SwiftUI
import AppKit
import UniformTypeIdentifiers

enum CustomizationScope: String, CaseIterable {
    case tileOnly = "tileOnly"
    case applyToFinder = "applyToFinder"
    
    var displayName: String {
        switch self {
        case .tileOnly: return "Tile Only"
        case .applyToFinder: return "Apply to Finder"
        }
    }
}

struct FolderCustomizationSheet: View {
    @Binding var isPresented: Bool
    @Binding var item: QuickItem
    @EnvironmentObject var appConfig: AppConfig
    
    @State private var scope: CustomizationScope = .tileOnly
    @State private var workingAppearance: TileAppearance
    @State private var previewImage: NSImage?
    @State private var isLoadingPreview = false
    @State private var showingImagePicker = false
    @State private var overlayImageURL: URL?
    @State private var selectedPresetID: String = "none"
    
    private let customizationService = FolderCustomizationService.shared
    
    init(isPresented: Binding<Bool>, item: Binding<QuickItem>) {
        self._isPresented = isPresented
        self._item = item
        let appearance = item.wrappedValue.tileAppearance ?? TileAppearance()
        self._workingAppearance = State(initialValue: appearance)
        self._selectedPresetID = State(initialValue: appearance.appliedPresetID ?? "none")
    }
    
    var body: some View {
        VStack(spacing: 20) {
            // Header
            HStack {
                Text("Customize Appearance")
                    .font(.title2)
                    .fontWeight(.semibold)
                
                Spacer()
                
                Button("Done") {
                    isPresented = false
                }
                .keyboardShortcut(.escape)
            }
            
            // Scope selector
            Picker("Scope", selection: $scope) {
                ForEach(CustomizationScope.allCases, id: \.self) { scope in
                    Text(scope.displayName).tag(scope)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: scope) { _ in
                updatePreview()
            }
            
            HStack(alignment: .top, spacing: 24) {
                // Controls
                VStack(alignment: .leading, spacing: 16) {
                    controlsSection
                }
                .frame(width: 280)
                
                // Preview
                VStack(spacing: 12) {
                    Text("Preview")
                        .font(.headline)
                    
                    previewSection
                }
                .frame(width: 200)
            }
            
            // Action buttons
            HStack {
                Spacer()
                
                if scope == .tileOnly {
                    Button("Reset") {
                        resetTileAppearance()
                    }
                    .disabled(workingAppearance.tint == nil && workingAppearance.overlayImageBookmark == nil)
                    
                    Button("Save") {
                        saveTileAppearance()
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button("Reset to System Icon") {
                        resetFinderIcon()
                    }
                    .disabled(!item.hasCustomFinderIcon)
                    
                    Button("Apply to Finder") {
                        applyToFinder()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(workingAppearance.tint == nil && workingAppearance.overlayImageBookmark == nil)
                }
            }
        }
        .padding(24)
        .frame(width: 540, height: 480)
        .overlay(
            Group {
                if !LicenseManager.shared.isProEffective {
                    InlineProUpsell(
                        title: "Customize with Pro",
                        subtitle: "Unlock folder colors and overlays.",
                        buttonTitle: "Start Trial",
                        secondaryTitle: "Upgrade",
                        onPrimary: { CrashReportingService.shared.reportEvent("trial_start_clicked", metadata: ["source": "folder_customization_sheet"]); LicenseManager.shared.startTrial { _ in } },
                        onSecondary: { NotificationCenter.default.post(name: Notification.Name("QF_ShowUpgradeModal"), object: nil) }
                    )
                    .padding(.horizontal, 8)
                }
            }
        )
        .onAppear {
            updatePreview()
        }
        .fileImporter(
            isPresented: $showingImagePicker,
            allowedContentTypes: [.png, .jpeg, .svg],
            allowsMultipleSelection: false
        ) { result in
            handleImageSelection(result)
        }
        // Disable interaction for Free tier
        .allowsHitTesting(LicenseManager.shared.isProEffective)
        .opacity(LicenseManager.shared.isProEffective ? 1.0 : 0.85)
    }
    
    @ViewBuilder
    private var controlsSection: some View {
        // Brand Preset section
        VStack(alignment: .leading, spacing: 8) {
            Text("Preset")
                .font(.headline)
            
            presetPicker
        }
        
        Divider()
        
        // Tint section
        VStack(alignment: .leading, spacing: 8) {
            Text("Tint")
                .font(.headline)
            
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 8) {
                ForEach(TintOption.allCases, id: \.self) { tint in
                    tintButton(for: tint)
                }
            }
        }
        
        Divider()
        
        // Overlay section
        VStack(alignment: .leading, spacing: 8) {
            Text("Overlay Image")
                .font(.headline)
            
            HStack {
                Button("Choose Image…") {
                    showingImagePicker = true
                }
                
                if workingAppearance.overlayImageBookmark != nil {
                    Button("Remove") {
                        workingAppearance.overlayImageBookmark = nil
                        overlayImageURL = nil
                        switchToCustom()
                        updatePreview()
                    }
                    .foregroundColor(.red)
                }
            }
            
            if workingAppearance.overlayImageBookmark != nil {
                // Overlay position
                VStack(alignment: .leading, spacing: 4) {
                    Text("Position")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    Picker("Position", selection: $workingAppearance.overlayPosition) {
                        ForEach(OverlayPosition.allCases, id: \.self) { position in
                            Text(position.displayName).tag(position)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: workingAppearance.overlayPosition) { _ in
                        switchToCustom()
                        updatePreview()
                    }
                }
                
                // Overlay scale
                VStack(alignment: .leading, spacing: 4) {
                    Text("Scale: \(Int(workingAppearance.overlayScale * 100))%")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    Slider(value: $workingAppearance.overlayScale, in: 0.25...1.5, step: 0.05) {
                        Text("Scale")
                    }
                    .onChange(of: workingAppearance.overlayScale) { _ in
                        switchToCustom()
                        updatePreview()
                    }
                }
                
                // Round mask toggle
                Toggle("Round Mask", isOn: $workingAppearance.overlayRounded)
                    .onChange(of: workingAppearance.overlayRounded) { _ in
                        switchToCustom()
                        updatePreview()
                    }
            }
        }
    }
    
    @ViewBuilder
    private var previewSection: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.tileBackground(appConfig.theme))
                .frame(width: 120, height: 120)
            
            if isLoadingPreview {
                ProgressView()
                    .scaleEffect(0.8)
            } else if let previewImage = previewImage {
                Image(nsImage: previewImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 80, height: 80)
            } else {
                Image(systemName: "folder")
                    .font(.system(size: 40))
                    .foregroundColor(.secondary)
            }
        }
        
        // Show custom Finder icon badge if applicable
        if scope == .applyToFinder && item.hasCustomFinderIcon {
            Text("Custom")
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(.blue, in: Capsule())
                .foregroundColor(.white)
        }
    }
    
    @ViewBuilder
    private var presetPicker: some View {
        let allOptions = ["none"] + BrandPreset.defaultLibrary.map(\.id) + (selectedPresetID == "custom" ? ["custom"] : [])
        
        Picker("Preset", selection: $selectedPresetID) {
            Text("None").tag("none")
            
            ForEach(BrandPreset.defaultLibrary) { preset in
                Text(preset.name).tag(preset.id)
            }
            
            if selectedPresetID == "custom" {
                Text("Custom").tag("custom")
            }
        }
        .pickerStyle(.menu)
        .onChange(of: selectedPresetID) { newPresetID in
            applyPreset(id: newPresetID)
        }
    }
    
    private func tintButton(for tint: TintOption) -> some View {
        Button {
            workingAppearance.tint = tint == .none ? nil : tint
            switchToCustom()
            updatePreview()
            // Mirror to Finder color tag for folder items
            if let url = BookmarkStore.shared.resolveBookmark(item.bookmarkData) {
                let colorName = tint.finderTagName
                FolderTaggingService.shared.setFinderColorTag(for: url, to: colorName, undoManager: NSApp.mainWindow?.undoManager)
            }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(tint.color?.swiftUIColor ?? Color.clear)
                    .frame(height: 32)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                    )
                
                if tint == .none {
                    Text("None")
                        .font(.caption)
                        .foregroundColor(.primary)
                } else if workingAppearance.tint == tint {
                    Image(systemName: "checkmark")
                        .foregroundColor(.white)
                        .font(.system(size: 12, weight: .bold))
                }
            }
        }
        .buttonStyle(.plain)
    }
    
    private func updatePreview() {
        isLoadingPreview = true
        
        // Get base image (folder icon or existing thumbnail)
        ThumbnailCache.shared.getThumbnail(for: item) { baseImage in
            let imageToUse = baseImage ?? NSImage(named: NSImage.folderName) ?? NSImage()
            
            // Apply customizations if any
            if workingAppearance.tint != nil || workingAppearance.overlayImageBookmark != nil {
                customizationService.composeTileImage(
                    baseImage: imageToUse,
                    appearance: workingAppearance
                ) { [weak self] customizedImage in
                    self?.previewImage = customizedImage ?? imageToUse
                    self?.isLoadingPreview = false
                }
            } else {
                previewImage = imageToUse
                isLoadingPreview = false
            }
        }
    }
    
    private func handleImageSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            
            // Create security-scoped bookmark for the image
            if let bookmarkData = BookmarkStore.shared.createBookmark(for: url) {
                workingAppearance.overlayImageBookmark = bookmarkData
                overlayImageURL = url
                switchToCustom()
                updatePreview()
            }
            
        case .failure(let error):
            AppLog.error("Failed to select image: \(error.localizedDescription)")
        }
    }
    
    private func applyPreset(id: String) {
        if id == "none" {
            // Clear all customizations
            workingAppearance = TileAppearance()
            overlayImageURL = nil
        } else if id != "custom" {
            // Apply brand preset
            if let preset = BrandPreset.defaultLibrary.first(where: { $0.id == id }) {
                customizationService.applyBrandPreset(preset, to: &workingAppearance)
                overlayImageURL = nil // SF Symbol, not file URL
            }
        }
        // If "custom", do nothing - just keep current settings
        
        updatePreview()
    }
    
    private func switchToCustom() {
        if selectedPresetID != "custom" && selectedPresetID != "none" {
            selectedPresetID = "custom"
            workingAppearance.appliedPresetID = nil
        }
    }
    
    private func saveTileAppearance() {
        item.tileAppearance = workingAppearance.tint == nil && workingAppearance.overlayImageBookmark == nil ? nil : workingAppearance
        appConfig.saveConfiguration()
        
        // Clear thumbnail cache for this item to force regeneration
        if let cacheKey = customizationService.generateCustomTileCacheKey(for: item) {
            ThumbnailCache.shared.clearCachedThumbnail(cacheKey: cacheKey)
        }
        
        isPresented = false
    }
    
    private func resetTileAppearance() {
        workingAppearance = TileAppearance()
        overlayImageURL = nil
        selectedPresetID = "none"
        updatePreview()
    }
    
    private func applyToFinder() {
        customizationService.applyFinderIcon(for: item, appearance: workingAppearance) { success in
            if success {
                // Update the item's tile appearance as well
                item.tileAppearance = workingAppearance.tint == nil && workingAppearance.overlayImageBookmark == nil ? nil : workingAppearance
                appConfig.saveConfiguration()
                
                // Clear thumbnail cache to force regeneration
                if let cacheKey = customizationService.generateCustomTileCacheKey(for: item) {
                    ThumbnailCache.shared.clearCachedThumbnail(cacheKey: cacheKey)
                }
            }
            
            isPresented = false
        }
    }
    
    private func resetFinderIcon() {
        customizationService.resetFinderIcon(for: item) { success in
            if success {
                // Also reset tile appearance
                item.tileAppearance = nil
                workingAppearance = TileAppearance()
                selectedPresetID = "none"
                appConfig.saveConfiguration()
                
                // Clear thumbnail cache
                if let cacheKey = customizationService.generateCustomTileCacheKey(for: item) {
                    ThumbnailCache.shared.clearCachedThumbnail(cacheKey: cacheKey)
                }
            }
            
            isPresented = false
        }
    }
}

// MARK: - NSColor to SwiftUI Color Extension

private extension NSColor {
    var swiftUIColor: Color {
        Color(self)
    }
}