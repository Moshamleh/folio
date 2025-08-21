import SwiftUI
import AppKit
import UniformTypeIdentifiers

// Bridge SwiftUI Color -> NSColor when needed in this file
extension Color {
    var nsColor: NSColor {
        #if canImport(AppKit)
        if let cg = self.cgColor {
            return NSColor(cgColor: cg) ?? NSColor.labelColor
        }
        if #available(macOS 12.0, *) {
            return NSColor(self)
        }
        return NSColor.labelColor
        #else
        return .white
        #endif
    }
}

// MARK: - Local shims to avoid missing target references
// These provide minimal implementations of types so this file can compile even if
// the original files are not part of the build target. If you later add the real
// files to the target, remove these shims and restore the original type usages.
fileprivate enum LocalTileMenuAction {
    case open, reveal, openWith, copyPath, renameLabel, remove
}

fileprivate struct InlineLabelEditorLocal: View {
    @Binding var text: String
    var placeholder: String
    var onCommit: () -> Void
    var onCancel: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        HStack {
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .focused($focused)
                .onSubmit { onCommit() }
                .onExitCommand { onCancel() }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.white.opacity(0.15), lineWidth: 1)
                )
        }
        .padding(.horizontal, 8)
        .onAppear { focused = true }
    }
}

fileprivate typealias TileMenuAction = LocalTileMenuAction

// Temporary inline implementation until ItemGridEmptyState.swift is added to project
fileprivate struct ItemGridEmptyState: View {
    var body: some View {
        VStack(spacing: 10) {
            Text("Nothing pinned yet")
                .font(.headline)
            HStack(spacing: 8) {
                // Inline key badges to avoid dependency on Kbd component in this file
                Text("⌘")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(.thickMaterial, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary, lineWidth: 1))
                    .accessibilityHidden(true)
                Text("K")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(.thickMaterial, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary, lineWidth: 1))
                    .accessibilityHidden(true)
            }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Press Command K to search or type a command")
            Text("Press ⌘K to search or type a command")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 16)
    }
}

// Temporary inline implementation until AccessibleText.swift is added to project
fileprivate enum AccessibleText {
    /// Returns a label color that meets ≥ 4.5:1 against the given background by choosing between system label, white, or black.
    static func labelColor(for background: NSColor) -> NSColor {
        let bg = background.usingColorSpace(.sRGB) ?? background
        let candidates: [NSColor] = [.labelColor, .white, .black]
        let best = candidates.max(by: { contrast($0, bg) < contrast($1, bg) }) ?? .labelColor
        // Ensure ≥ 4.5:1. If still low (rare on system tints), fall back to white or black whichever is higher.
        return contrast(best, bg) >= 4.5 ? best : (contrast(.white, bg) >= contrast(.black, bg) ? .white : .black)
    }

    /// Optional subtle outline when contrast is borderline to help legibility on busy backgrounds.
    static func outlineOpacity(for background: NSColor) -> CGFloat {
        let bg = background.usingColorSpace(.sRGB) ?? background
        let ratio = max(contrast(.labelColor, bg), max(contrast(.white, bg), contrast(.black, bg)))
        return ratio < 5.0 ? 0.25 : 0.0
    }

    // MARK: - Contrast
    private static func contrast(_ fg: NSColor, _ bg: NSColor) -> CGFloat {
        func relLum(_ c: NSColor) -> CGFloat {
            let c = c.usingColorSpace(.sRGB) ?? c
            func chan(_ v: CGFloat) -> CGFloat {
                let v = v
                return (v <= 0.03928) ? (v / 12.92) : pow((v + 0.055)/1.055, 2.4)
            }
            return 0.2126 * chan(c.redComponent) + 0.7152 * chan(c.greenComponent) + 0.0722 * chan(c.blueComponent)
        }
        let L1 = relLum(fg) + 0.05, L2 = relLum(bg) + 0.05
        return max(L1, L2) / min(L1, L2)
    }
}

fileprivate typealias RightClickMenuHost = LocalRightClickMenuHost
fileprivate typealias InlineLabelEditor = InlineLabelEditorLocal

fileprivate struct LocalRightClickMenuHost: NSViewRepresentable {
    let itemID: UUID
    let selectionProvider: () -> Set<UUID>
    let onPrepare: (UUID) -> Void
    let onAction: (LocalTileMenuAction) -> Void

    func makeNSView(context: Context) -> NSView {
        let v = HostView()
        v.configure(itemID: itemID, selectionProvider: selectionProvider, onPrepare: onPrepare, onAction: onAction)
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? HostView)?.configure(itemID: itemID, selectionProvider: selectionProvider, onPrepare: onPrepare, onAction: onAction)
    }

    final class HostView: NSView {
        private var itemID: UUID!
        private var selectionProvider: (() -> Set<UUID>)!
        private var onPrepare: ((UUID) -> Void)!
        private var onAction: ((LocalTileMenuAction) -> Void)!

        func configure(itemID: UUID,
                       selectionProvider: @escaping () -> Set<UUID>,
                       onPrepare: @escaping (UUID) -> Void,
                       onAction: @escaping (LocalTileMenuAction) -> Void) {
            self.itemID = itemID
            self.selectionProvider = selectionProvider
            self.onPrepare = onPrepare
            self.onAction = onAction
        }

        override func rightMouseDown(with event: NSEvent) {
            guard itemID != nil else { return }
            onPrepare(itemID)
            let selected = selectionProvider()
            let isMulti = selected.count > 1

            let menu = NSMenu()
            let openTitle = isMulti ? "Open \(selected.count) Items" : "Open"
            menu.addItem(withTitle: openTitle, action: #selector(handleOpen), keyEquivalent: "\r")
            let revealTitle = isMulti ? "Reveal \(selected.count) Items in Finder" : "Reveal in Finder"
            let revealItem = NSMenuItem(title: revealTitle, action: #selector(handleReveal), keyEquivalent: "\r")
            revealItem.keyEquivalentModifierMask = [.command]
            menu.addItem(revealItem)

            menu.addItem(NSMenuItem.separator())
            let openWith = NSMenuItem(title: "Open With…", action: #selector(handleOpenWith), keyEquivalent: "")
            openWith.isEnabled = !isMulti
            menu.addItem(openWith)

            let copy = NSMenuItem(title: isMulti ? "Copy Paths" : "Copy Path", action: #selector(handleCopyPath), keyEquivalent: "c")
            copy.keyEquivalentModifierMask = [.command]
            menu.addItem(copy)

            let rename = NSMenuItem(title: "Rename Label", action: #selector(handleRename), keyEquivalent: "l")
            rename.keyEquivalentModifierMask = [.command]
            rename.isEnabled = !isMulti
            menu.addItem(rename)

            menu.addItem(NSMenuItem.separator())
            let remove = NSMenuItem(title: isMulti ? "Remove \(selected.count) Items" : "Remove from QuickFolder", action: #selector(handleRemove), keyEquivalent: "\u{8}")
            menu.addItem(remove)

            NSMenu.popUpContextMenu(menu, with: event, for: self)
        }

        @objc private func handleOpen() { onAction(.open) }
        @objc private func handleReveal() { onAction(.reveal) }
        @objc private func handleOpenWith() { onAction(.openWith) }
        @objc private func handleCopyPath() { onAction(.copyPath) }
        @objc private func handleRename() { onAction(.renameLabel) }
        @objc private func handleRemove() { onAction(.remove) }

        override var acceptsFirstResponder: Bool { true }
    }
}

enum MoveDestination {
    case recent(RecentDestination)
}

// Top-level helper used by grid tiles
fileprivate func gridTileHelpText(for item: QuickItem) -> String {
    guard let url = BookmarkStore.shared.url(for: item) else { return item.displayName }
    let path = url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    var parts: [String] = [path]
    if let values = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
       let mod = values.contentModificationDate {
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .short
        parts.append("Updated \(df.string(from: mod))")
    }
    return parts.joined(separator: " — ")
}

struct ItemGridView: View {
    @EnvironmentObject var appConfig: AppConfig
    @EnvironmentObject var accessibilityService: AccessibilityService
    @State private var hoveredItem: QuickItem?
    @State private var dragOver = false
    @State private var draggedItem: QuickItem?
    // Inline label editing state
    @State private var inlineEditingID: UUID?
    @State private var editingText: String = ""
    @State private var dragOffset: CGSize = .zero
    @State private var quickLookIndex: Int = 0
    @State private var selectionAnchorID: UUID? = nil
    @State private var gridHeight: CGFloat = 0
    @State private var debouncedQuery: String = ""
    @State private var queryDebounceWorkItem: DispatchWorkItem? = nil
    @Binding var showToast: Bool
    @Binding var toastMessage: String
    @Binding var panelPulse: Bool
    @State private var showingCustomizationSheet = false
    @State private var itemToCustomize: QuickItem?
    @State private var showingMoveSheet = false
    @State private var itemsToMove: [QuickItem] = []
    
    // DnD visual feedback states
    @State private var reorderHoverID: UUID? = nil
    @State private var springLoadID: UUID? = nil
    @State private var springLoadWorkItem: DispatchWorkItem? = nil
    
    @State private var columnCount: Int = 3
    private var columns: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: appConfig.computedInterItemSpacing), count: columnCount) }
    
    private var currentItems: [QuickItem] {
        // Use current group's items if groups exist, otherwise fall back to legacy items
        if let currentGroup = appConfig.currentGroup {
            return currentGroup.items
        } else {
            return appConfig.items
        }
    }
    
    private var filteredItems: [QuickItem] {
        let q = debouncedQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return currentItems }
        let lower = q.lowercased()
        return currentItems.filter { item in
            let name = item.displayName.lowercased()
            let label = (item.customLabel ?? "").lowercased()
            let ext = (item.lastResolvedURL ?? BookmarkStore.shared.resolveBookmark(item.bookmarkData))?.pathExtension.lowercased() ?? ""
            return name.contains(lower) || label.contains(lower) || (!ext.isEmpty && ext.contains(lower))
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { updateColumns(width: proxy.size.width) }
                    .onChange(of: proxy.size.width) { _ in updateColumns(width: proxy.size.width) }
            }
            .frame(height: 0)
            
            // Debounce query input for perf
            .onChange(of: appConfig.query) { newValue in
                queryDebounceWorkItem?.cancel()
                let work = DispatchWorkItem { debouncedQuery = newValue }
                queryDebounceWorkItem = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
            }
            if filteredItems.isEmpty {
                if appConfig.query.isEmpty {
                    ItemGridEmptyState()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 8) {
                        Text("No results")
                            .font(.headline)
                            .foregroundColor(.secondary)
                        Button("Clear Search") {
                            appConfig.query = ""
                        }
                        .buttonStyle(.bordered)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                gridView
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .focusGrid)) { _ in
            // Focus the grid by setting focus to current selection or first item
            if let selected = appConfig.selectedItems.first,
               let item = filteredItems.first(where: { $0.id == selected }) {
                appConfig.focusedItemID = item.id
            } else if let first = filteredItems.first {
                appConfig.focusedItemID = first.id
                appConfig.selectedItems = [first.id]
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $dragOver) { providers in
            handleDrop(providers: providers)
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(dragOver ? Color.accentColor.opacity(0.1) : Color.clear)
                .animation(accessibilityService.animation(dragOver), value: dragOver)
        )
        .onKeyDown { event in
            handleKeyDown(event)
        }
        .onTapGesture {
            // Clear selection when tapping empty space
            appConfig.clearSelection()
            appConfig.focusedItemID = nil
            selectionAnchorID = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            // Preheat thumbnails when window becomes key
            preheatThumbnails()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Preheat thumbnails when app becomes active
            preheatThumbnails()
        }
        .sheet(isPresented: $showingCustomizationSheet) {
            if let itemToCustomize = itemToCustomize,
               let index = appConfig.items.firstIndex(where: { $0.id == itemToCustomize.id }) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Customize Appearance")
                            .font(.title3)
                            .fontWeight(.semibold)
                        Spacer()
                        Button("Done") { showingCustomizationSheet = false }
                            .keyboardShortcut(.escape)
                    }
                    Divider()
                    Text(appConfig.items[index].displayName)
                        .font(.headline)
                    Text("Full customization UI is unavailable in this build. You can still set a preset from the context menu.")
                        .font(.callout)
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .padding(24)
                .frame(width: 420, height: 240)
            }
        }
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 48))
                .foregroundColor(.secondary.opacity(0.6))
            
            VStack(spacing: 8) {
                Text("Drop your most-used files here")
                    .font(.headline)
                    .foregroundColor(.primaryText(appConfig.theme))
                
                Text("Or quick-add a common location:")
                    .font(.subheadline)
                    .foregroundColor(.secondaryText(appConfig.theme))
            }
            
            HStack(spacing: 12) {
                quickAddButton("Desktop", systemImage: "desktopcomputer") {
                    addDesktop()
                }
                
                quickAddButton("Downloads", systemImage: "arrow.down.circle") {
                    addDownloads()
                }
                
                quickAddButton("Pick Folder…", systemImage: "folder") {
                    pickFolder()
                }
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private var gridView: some View {
        ScrollView {
            GeometryReader { proxy in
                Color.clear.onAppear { gridHeight = proxy.size.height }
                              .onChange(of: proxy.size.height) { _ in gridHeight = proxy.size.height }
            }
            .frame(height: 0)
            LazyVGrid(columns: columns, spacing: appConfig.computedInterItemSpacing) {
                // Filtered chip
                if !appConfig.query.isEmpty {
                    HStack(spacing: 6) {
                        Text("Showing \(filteredItems.count) of \(currentItems.count)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Button(action: { appConfig.query = "" }) {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .buttonStyle(.plain)
                        .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                    .gridCellColumns(columnCount)
                }
                
                ForEach(filteredItems, id: \.id) { item in
                    ItemTileView(
                        item: item,
                        isSelected: appConfig.selectedItems.contains(item.id),
                        isHovered: hoveredItem?.id == item.id,
                        isDragged: draggedItem?.id == item.id
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(appConfig.focusedItemID == item.id ? Color.accentColor.opacity(0.8) : Color.clear, lineWidth: 3)
                    )
                    .help(gridTileHelpText(for: item))
                    .overlay(alignment: .top) {
                        // Insertion indicator for reorder
                        if reorderHoverID == item.id {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color.accentColor.opacity(0.8))
                                .frame(height: 3)
                                .padding(.horizontal, 8)
                                .transition(.opacity)
                        }
                    }
                    .background(
                        RightClickMenuHost(
                            itemID: item.id,
                            selectionProvider: { appConfig.selectedItems },
                            onPrepare: { id in
                                // Ensure right-clicked tile is part of selection
                                if !appConfig.selectedItems.contains(id) {
                                    appConfig.selectedItems = [id]
                                    appConfig.focusedItemID = id
                                }
                            },
                            onAction: { action in
                                handleMenuAction(action, anchorItem: item)
                            }
                        )
                    )
                    .onTapGesture(count: 2) {
                        openItem(item)
                    }
                    .onHover { hovering in
                        hoveredItem = hovering ? item : nil
                        if hovering && draggedItem != nil {
                            scheduleSpringLoad(for: item)
                        }
                    }
                    .simultaneousGesture(
                        LongPressGesture(minimumDuration: 0.0)
                            .sequenced(before: DragGesture(minimumDistance: 0))
                            .onEnded { value in
                                // Right-click menu is handled by RightClickMenuHost via NSView
                            }
                    )
                    .simultaneousGesture(
                        TapGesture()
                            .onEnded { _ in
                                let isCommandPressed = NSEvent.modifierFlags.contains(.command)
                                let isShiftPressed = NSEvent.modifierFlags.contains(.shift)
                                appConfig.selectItem(item, isCommandPressed: isCommandPressed, isShiftPressed: isShiftPressed)
                                // Update focus and selection anchor
                                appConfig.focusedItemID = item.id
                                if isShiftPressed {
                                    if selectionAnchorID == nil {
                                        selectionAnchorID = item.id
                                    }
                                } else if !isCommandPressed {
                                    selectionAnchorID = item.id
                                }
                            }
                    )
                    .onHover { hovering in
                        hoveredItem = hovering ? item : nil
                    }
                    .onDrag {
                        // Visual feedback + start drag-out
                        draggedItem = item
                        let itemsToDrag = appConfig.selectedItems.contains(item.id) ? appConfig.selectedItemObjects : [item]
                        return createDragProvider(for: itemsToDrag)
                    }
                    .dropDestination(for: QuickItem.self) { droppedItems, location in
                        // Handle reorder
                        guard let droppedItem = droppedItems.first,
                              let sourceIndex = appConfig.items.firstIndex(where: { $0.id == droppedItem.id }),
                              let destinationIndex = appConfig.items.firstIndex(where: { $0.id == item.id }) else {
                            reorderHoverID = nil
                            springLoadWorkItem?.cancel(); springLoadWorkItem = nil
                            springLoadID = nil
                            return false
                        }
                        
                        withAnimation(accessibilityService.animation(true)) {
                            appConfig.moveItem(from: sourceIndex, to: destinationIndex)
                        }
                        reorderHoverID = nil
                        springLoadWorkItem?.cancel(); springLoadWorkItem = nil
                        springLoadID = nil
                        return true
                    } isTargeted: { isTargeted in
                        // Visual feedback for drop target
                        reorderHoverID = isTargeted ? item.id : nil
                        if isTargeted {
                            scheduleSpringLoad(for: item)
                        } else {
                            springLoadWorkItem?.cancel(); springLoadWorkItem = nil
                            springLoadID = nil
                        }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .focusGrid)) { _ in
                        // End editing when returning to grid
                        inlineEditingID = nil
                    }
                }
                
                // Inline label editor overlay
                if let editingID = inlineEditingID, let editingItem = appConfig.items.first(where: { $0.id == editingID }) {
                    InlineLabelEditor(text: $editingText,
                                      placeholder: editingItem.displayName,
                                      onCommit: {
                                          let trimmed = editingText.trimmingCharacters(in: .whitespacesAndNewlines)
                                          appConfig.updateItemLabel(editingID, label: trimmed.isEmpty ? nil : trimmed)
                                          inlineEditingID = nil
                                      },
                                      onCancel: {
                                          inlineEditingID = nil
                                      })
                    .gridCellColumns(columnCount)
                }
                
                // Add button if not at capacity
                if appConfig.items.count < 16 {
                    addButton
                }
            }
            .padding(16)
        }
    }
    
    private var addButton: some View {
        let size = appConfig.computedTileSize
        return Button {
            pickFolder()
        } label: {
            VStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .light))
                    .foregroundColor(.secondary)
                
                Text("Add")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.tileBackground(appConfig.theme))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.secondary.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(appConfig.items.count >= 16)
    }
    
    private func quickAddButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 12))
                Text(title)
                    .font(.caption)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.regularMaterial, in: Capsule())
        }
        .buttonStyle(.plain)
    }
    
    @ViewBuilder
    private func itemContextMenu(for item: QuickItem) -> some View {
        let selectedItems = appConfig.selectedItemObjects
        let isMultiSelect = selectedItems.count > 1
        
        if isMultiSelect {
            Button("Open \(selectedItems.count) Items") {
                for selectedItem in selectedItems {
                    openItem(selectedItem)
                }
            }
            
            Button("Reveal \(selectedItems.count) Items in Finder") {
                for selectedItem in selectedItems {
                    revealItem(selectedItem)
                }
            }
            
            Divider()
            
            Button("Remove \(selectedItems.count) Items") {
                appConfig.removeItems(selectedItems)
            }
        } else {
            Button("Open") {
                openItem(item)
            }
            
            Button("Reveal in Finder") {
                revealItem(item)
            }
            
            Divider()
            
            let healthMonitor = BookmarkHealthMonitor.shared
            if healthMonitor.needsRelocation(item.id) || item.lastResolvedURL == nil {
                Button("Relocate…") {
                    relocateItem(item)
                }
                if AppConfig.shared.experimentalZSRP && shouldShowZSRP(item: item) {
                    Button("Relocate (ZSRP)") {
                        // Trigger ZSRP flow explicitly
                        RebindCoordinator.shared.suggestRebind(for: item) { decision in
                            switch decision {
                            case .some(.auto(let url, _)):
                                // Auto accept
                                BookmarkStore.shared.rebindBookmark(for: item) { _ in }
                                NotificationCenter.default.post(name: .performSpotlightReindex, object: nil)
                            case .some(.manual(let list)):
                                // Present review sheet with top 3 candidates
                                let top = Array(list.prefix(3))
                                // Present as a transient NSWindow sheet using SwiftUI helper
                                ReviewSheetPresenter.present(
                                    ReviewMatchesSheet(item: item, candidates: top) { chosen in
                                        BookmarkStore.shared.rebindBookmark(for: item, to: chosen) { updated in
                                            if let updated = updated { appConfig.updateItem(updated) }
                                            NotificationCenter.default.post(name: .performSpotlightReindex, object: nil)
                                            InfoHUDCenter.success("Rebound to \(chosen.lastPathComponent)")
                                        }
                                    }
                                )
                            case .some(nil):
                                break
                            case .none:
                                break
                            }
                        }
                    }
                    .accessibilityLabel("Relocate pin using privacy-preserving match")
                }
            }
            
            if healthMonitor.isICloudDownloading(item.id) {
                Button("Retry iCloud Download") {
                    healthMonitor.retryICloudDownload(for: item)
                }
            }

            // Helper: smart visibility
            
            
            // Move to Group submenu (placeholder for future groups feature)
            Menu("Move to Group") {
                Button("Main (Current)") {
                    // Already in main group
                }
                .disabled(true)
                
                Text("Additional groups available in Pro")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            // Move to... submenu
            Menu("Move to…") {
                let recentDestinations = appConfig.fetchRecentDestinationsSorted()
                
                ForEach(recentDestinations) { destination in
                    Button(destination.name) {
                        // Update recent destination usage
                        appConfig.updateRecentDestinationUsage(uniqueID: destination.uniqueID)
                        
                        // Perform move
                        performMove(items: [item], to: destination.folderBookmark, destinationName: destination.name)
                    }
                }
                
                if !recentDestinations.isEmpty {
                    Divider()
                }
                
                Button("Choose…") {
                    chooseDestinationAndMove(items: [item])
                }
            }
            
            Divider()
            
            Button("Copy Path") {
                copyPath(for: item)
            }
            
            Button("Copy Filename") {
                copyFilename(for: item)
            }
            
            Divider()
            
            Button("Edit Label…") {
                editLabel(for: item)
            }
            
            if item.customLabel != nil {
                Button("Clear Label") {
                    clearLabel(for: item)
                }
            }
            
            Divider()
            
            Button("Customize Appearance…") {
                if LicenseManager.shared.isProEffective {
                    customizeAppearance(for: item)
                } else {
                    CrashReportingService.shared.reportEvent("upgrade_modal_shown", metadata: ["source": "context_menu/customize_appearance"])
                    NotificationCenter.default.post(name: Notification.Name("QF_ShowUpgradeModal"), object: nil)
                }
            }
            .overlay(alignment: .trailing) {
                if !LicenseManager.shared.isProEffective {
                    Label("Pro", systemImage: "crown.fill")
                        .labelStyle(.titleAndIcon)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.thinMaterial, in: Capsule())
                }
            }
            .overlay(alignment: .bottomLeading) {
                if !LicenseManager.shared.isProEffective {
                    Text("Folder colors are a Pro feature.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(.top, 2)
                }
            }
            .help(!LicenseManager.shared.isProEffective ? "Folder colors are a Pro feature." : "")
            
            if item.hasCustomFinderIcon {
                Button("Reset Finder Icon") {
                    resetFinderIcon(for: item)
                }
            }
            
            Divider()
            
            Button("Remove") {
                removeItem(item)
            }
        }
    }
    
    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        let currentItemCount = currentItems.count
        let availableSlots = 16 - currentItemCount
        guard availableSlots > 0 else {
            showToastMessage("Limit reached in v0.1 (16 items)")
            return false
        }
        
        var addedCount = 0
        var duplicateCount = 0
        let group = DispatchGroup()
        
        for provider in providers.prefix(availableSlots + 10) { // Check more for duplicates
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, error in
                defer { group.leave() }
                
                guard let data = item as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else {
                    return
                }
                
                if let bookmarkData = BookmarkStore.shared.createBookmark(for: url) {
                    let quickItem = QuickItem(
                        displayName: url.lastPathComponent,
                        bookmarkData: bookmarkData,
                        resolvedURL: url
                    )
                    
                    DispatchQueue.main.async {
                        // Check for duplicates across all groups
                        let isDuplicate = appConfig.groups.contains { group in
                            group.isDuplicate(quickItem) != nil
                        }
                        
                        if isDuplicate {
                            duplicateCount += 1
                        } else {
                            // Add to current group or legacy items
                            if let currentGroupID = appConfig.currentGroupID {
                                if appConfig.addItemToGroup(quickItem, groupID: currentGroupID) {
                                    addedCount += 1
                                }
                            } else if appConfig.addItem(quickItem) {
                                addedCount += 1
                            }
                        }
                    }
                }
            }
        }
        
        group.notify(queue: .main) {
            if duplicateCount > 0 {
                let message = duplicateCount == 1 ? "Already added" : "\(duplicateCount) items already added"
                showToastMessage(message)
            } else if addedCount > 0 {
                // Pin-on-drop behavior
                if appConfig.pinOnDrop {
                    // Add newly added items to pinnedShortcuts
                    let newlyAdded: [QuickItem]
                    if let currentGroupID = appConfig.currentGroupID,
                       let group = appConfig.groups.first(where: { $0.id == currentGroupID }) {
                        newlyAdded = group.items.suffix(addedCount)
                    } else {
                        newlyAdded = appConfig.items.suffix(addedCount)
                    }
                    for item in newlyAdded {
                        if !appConfig.pinnedShortcuts.contains(where: { $0.id == item.id }) {
                            appConfig.pinnedShortcuts.append(item)
                        }
                    }
                    appConfig.saveConfiguration()
                    if let firstURL = newlyAdded.first.flatMap({ BookmarkStore.shared.url(for: $0) }) {
                        InfoHUDCenter.success("Pinned + added to Recents", actionTitle: "Open Containing Folder", actionURL: firstURL.deletingLastPathComponent())
                    } else {
                        showToastMessage("Pinned + added to Recents")
                    }
                } else {
                    showToastMessage("Added to Recents")
                }
                NotificationCenter.default.post(
                    name: .itemsDropped,
                    object: nil,
                    userInfo: ["count": addedCount]
                )
            }
        }
        
        return true
    }
    
    private func handleKeyDown(_ event: NSEvent) -> Bool {
        // Command-based shortcuts available anytime
        if event.modifierFlags.contains(.command) {
            switch event.keyCode {
            case 18: switchToGroup(index: 0); return true // ⌘1
            case 19: switchToGroup(index: 1); return true // ⌘2
            case 20: switchToGroup(index: 2); return true // ⌘3
            case 21: switchToGroup(index: 3); return true // ⌘4
            case 36: // ⌘Enter -> Reveal in Finder
                if let id = appConfig.focusedItemID, let item = currentItems.first(where: { $0.id == id }) {
                    revealItem(item)
                    return true
                }
            case 8: // C key with ⌘ -> Copy paths
                if let ids = focusedSelectionIDs(), !ids.isEmpty {
                    copyPaths(for: ids)
                    return true
                }
            case 37: // L key with ⌘ -> Edit label
                if let id = appConfig.focusedItemID, let item = currentItems.first(where: { $0.id == id }) {
                    editLabel(for: item)
                    return true
                }
            default:
                break
            }
        }
        
        // Navigation and non-command actions
        switch event.keyCode {
        case 123: return moveFocus(.left, with: event)   // Left Arrow
        case 124: return moveFocus(.right, with: event)  // Right Arrow
        case 125: return moveFocus(.down, with: event)   // Down Arrow
        case 126: return moveFocus(.up, with: event)     // Up Arrow
        case 115: return moveFocus(.home, with: event)   // Home
        case 119: return moveFocus(.end, with: event)    // End
        case 116: return moveFocus(.pageUp, with: event) // Page Up
        case 121: return moveFocus(.pageDown, with: event) // Page Down
        case 53: // Escape clears query and returns focus to grid
            if !appConfig.query.isEmpty {
                appConfig.query = ""
                NotificationCenter.default.post(name: .focusGrid, object: nil)
                return true
            }
            return false
        case 49: // Space -> Quick Look
            return quickLookFocusedOrSelection()
        case 51: // Delete
            return handleDelete(with: event)
        case 36: // Enter -> Open
            if let id = appConfig.focusedItemID, let item = currentItems.first(where: { $0.id == id }) {
                openItem(item)
                return true
            }
            return false
        default:
            return false
        }
    }
    
    // MARK: - Keyboard helpers
    private func updateColumns(width: CGFloat) {
        let tile = appConfig.computedTileSize
        let spacing: CGFloat = appConfig.computedInterItemSpacing
        let sidePadding: CGFloat = 32
        let available = max(0, width - sidePadding)
        let perCol = Int(max(1, floor((available + spacing) / (tile + spacing))))
        columnCount = perCol
    }
    
    private func estimatedVisibleRows() -> Int {
        let tile = appConfig.computedTileSize
        let verticalSpacing: CGFloat = appConfig.computedInterItemSpacing
        // Grid has 16 padding in VStack gridView, account minimally
        let available = max(0, gridHeight - 16)
        let rows = Int(max(1, floor((available + verticalSpacing) / (tile + verticalSpacing))))
        return rows
    }
    
    private func focusedSelectionIDs() -> [UUID]? {
        // If multi-selected, use selection; else single focused
        // Ensure only IDs from current filtered set are considered
        let allowed = Set(filteredItems.map { $0.id })
        let selected = appConfig.selectedItems.filter { allowed.contains($0) }
        if !selected.isEmpty { return Array(selected) }
        if let id = appConfig.focusedItemID, allowed.contains(id) { return [id] }
        return nil
    }
    
    private func copyPaths(for ids: [UUID]) {
        let items = currentItems.filter { ids.contains($0.id) }
        let urls = items.compactMap { resolveItemURL($0) }
        guard !urls.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects(urls as [NSURL])
        if items.count == 1 { showToastMessage("Path copied to clipboard") }
        else { showToastMessage("Copied \(items.count) paths") }
    }
    
    private func quickLookFocusedOrSelection() -> Bool {
        if !appConfig.selectedItems.isEmpty {
            let items = currentItems.filter { appConfig.selectedItems.contains($0.id) }
            if items.isEmpty { return false }
            if items.count == 1 { previewItem(items[0]); return true }
            previewItems(items); return true
        }
        if let id = appConfig.focusedItemID, let item = currentItems.first(where: { $0.id == id }) {
            previewItem(item); return true
        }
        return false
    }

    // MARK: - ZSRP visibility
    private func shouldShowZSRP(item: QuickItem) -> Bool {
        let optionDown = NSEvent.modifierFlags.contains(.option)
        #if DEBUG
        return true
        #else
        if BookmarkHealthMonitor.shared.needsRelocation(item.id) { return true }
        if optionDown && AppConfig.shared.experimentalZSRP { return true }
        return PinHealthService.shared.needsRelocation(url: BookmarkStore.shared.url(for: item))
        #endif
    }
    
    private func handleDelete(with event: NSEvent) -> Bool {
        // If ⌘ delete -> Trash selected
        if event.modifierFlags.contains(.command) {
            let items = currentItems.filter { appConfig.selectedItems.contains($0.id) }
            if items.isEmpty { return false }
            moveSelectedToTrash(); return true
        }
        // else remove from QuickFolder with confirm
        let items = currentItems.filter { appConfig.selectedItems.contains($0.id) }
        if items.isEmpty, let id = appConfig.focusedItemID, let item = currentItems.first(where: { $0.id == id }) {
            confirmRemove(items: [item]); return true
        } else if !items.isEmpty {
            confirmRemove(items: items); return true
        }
        return false
    }
    
    private func confirmRemove(items: [QuickItem]) {
        if items.count <= 1 {
            appConfig.removeItems(items)
            return
        }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Remove \(items.count) items from QuickFolder?"
        alert.informativeText = "This does not delete the files from disk."
        alert.addButton(withTitle: "Remove")
        alert.addButton(withTitle: "Cancel")
        let res = alert.runModal()
        guard res == .alertFirstButtonReturn else { return }
        appConfig.removeItems(items)
    }
    
    private func moveFocus(_ direction: AppConfig.GridDirection, with event: NSEvent) -> Bool {
        let items = filteredItems
        guard !items.isEmpty else { return false }
        let columns = max(1, columnCount)
        let count = items.count
        let isShift = event.modifierFlags.contains(.shift)
        
        // Determine starting index
        let startIndex: Int
        if let focused = appConfig.focusedItemID, let idx = appConfig.index(of: focused, in: items) {
            startIndex = idx
        } else {
            startIndex = 0
        }
        
        // Compute next index, using visible rows for page jumps
        let next: Int
        switch direction {
        case .pageUp:
            let step = columns * max(1, estimatedVisibleRows())
            next = max(0, startIndex - step)
        case .pageDown:
            let step = columns * max(1, estimatedVisibleRows())
            next = min(count - 1, startIndex + step)
        default:
            next = appConfig.neighborIndex(from: startIndex, direction: direction, columns: columns, count: count)
        }
        
        let targetID = items[next].id
        appConfig.focusedItemID = targetID
        if isShift {
            // Extend selection from anchor
            let anchor = selectionAnchorID ?? items[startIndex].id
            selectionAnchorID = anchor
            let a = appConfig.index(of: anchor, in: items) ?? 0
            let lo = min(a, next), hi = max(a, next)
            appConfig.selectedItems = Set(items[lo...hi].map { $0.id })
        } else {
            // Single select on move
            selectionAnchorID = targetID
            appConfig.selectedItems = [targetID]
        }
        return true
    }
    
    private func openItem(_ item: QuickItem) {
        guard let url = resolveItemURL(item) else {
            showToastMessage("Item not found - try Relocate")
            return
        }
        
        var updatedItem = item
        updatedItem.updateLastAccessed()
        appConfig.updateItem(updatedItem)
        
        BookmarkStore.shared.openWithDefaultApp(url)
    }
    
    private func revealItem(_ item: QuickItem) {
        guard let url = resolveItemURL(item) else {
            showToastMessage("Item not found - try Relocate")
            return
        }
        
        BookmarkStore.shared.revealInFinder(url)
    }
    
    private func openWith(_ items: [QuickItem]) {
        let urls = items.compactMap { resolveItemURL($0) }
        guard !urls.isEmpty else { return }
        BookmarkStore.shared.openWithPicker(urls: urls)
    }
    
    private func previewItem(_ item: QuickItem) {
        guard let url = resolveItemURL(item) else {
            revealItem(item) // Fallback to reveal
            return
        }
        
        QuickLookService.shared.previewItem(at: url)
    }
    
    private func previewItems(_ items: [QuickItem]) {
        let urls = items.compactMap { resolveItemURL($0) }
        guard !urls.isEmpty else { return }
        
        QuickLookService.shared.previewItems(at: urls, startingAt: quickLookIndex)
    }
    
    // MARK: - DnD helpers
    private func createDragProvider(for items: [QuickItem]) -> NSItemProvider {
        let provider = NSItemProvider()
        
        // Resolve URLs with security-scoped access
        let urlsWithBookmarks = items.compactMap { item -> (URL, Data)? in
            guard let url = resolveItemURL(item) else { return nil }
            return (url, item.bookmarkData)
        }
        
        // For single item, register the URL directly
        if urlsWithBookmarks.count == 1, let (_, bookmark) = urlsWithBookmarks.first {
            provider.registerFileRepresentation(forTypeIdentifier: UTType.fileURL.identifier, 
                                               fileOptions: [],
                                               visibility: .all) { completion in
                // Use withSecurityScope for proper lifecycle management
                let result = withSecurityScope(bookmark: bookmark) { scopedURL in
                    return scopedURL
                }
                completion(result, result != nil, nil)
                return nil
            }
        } else if urlsWithBookmarks.count > 1 {
            // For multiple items, register each URL
            for (_, bookmark) in urlsWithBookmarks {
                provider.registerFileRepresentation(forTypeIdentifier: UTType.fileURL.identifier,
                                                   fileOptions: [],
                                                   visibility: .all) { completion in
                    // Use withSecurityScope for proper lifecycle management
                    let result = withSecurityScope(bookmark: bookmark) { scopedURL in
                        return scopedURL
                    }
                    completion(result, result != nil, nil)
                    return nil
                }
            }
        }
        
        // Note: We intentionally avoid registering custom objects here because
        // QuickItem does not conform to NSItemProviderWriting. The file representations above are sufficient.
        // Document default behavior: Finder treats external drop as copy by default; user can hold Command to move.
        if NSEvent.modifierFlags.contains(.command) {
            // We don't need to perform app-side move since we keep bookmarks; this is just a note.
        }
        return provider
    }
    
    private func scheduleSpringLoad(for item: QuickItem) {
        springLoadWorkItem?.cancel()
        let work = DispatchWorkItem { [weak accessibilityService] in
            if draggedItem != nil {
                springLoadID = item.id
                // Visual pulse to indicate spring-load
                withAnimation(accessibilityService?.animation(true)) {
                    panelPulse = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    panelPulse = false
                }
                // Optional: open folder if the tile is a folder
                if let url = resolveItemURL(item), url.hasDirectoryPath {
                    FileOpenRouter.open(url)
                }
            }
        }
        springLoadWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }
    
    private func relocateItem(_ item: QuickItem) {
        BookmarkHealthMonitor.shared.relocateItem(item) { updatedItem in
            guard let updatedItem = updatedItem else {
                showToastMessage("Failed to relocate item")
                return
            }
            appConfig.updateItem(updatedItem)
            showToastMessage("Item relocated successfully")
        }
    }
    
    private func preheatThumbnails() {
        // Preheat thumbnails for visible items
        let visibleItems = filteredItems.prefix(columnCount * estimatedVisibleRows())
        ThumbnailCache.shared.preheatThumbnails(for: Array(visibleItems))
    }
    
    private func removeItem(_ item: QuickItem) {
        // Remove from current group or legacy items
        if let currentGroupID = appConfig.currentGroupID {
            appConfig.removeItemFromGroup(item, groupID: currentGroupID)
        } else {
            appConfig.removeItem(item)
        }
    }
    
    private func copyPath(for item: QuickItem) {
        guard let url = item.lastResolvedURL ?? BookmarkStore.shared.resolveBookmark(item.bookmarkData) else {
            showToastMessage("Could not resolve file path")
            return
        }
        BookmarkStore.shared.copyPaths([url])
        showToastMessage("Path copied to clipboard")
    }
    
    private func copyPaths(for items: [QuickItem]) {
        let urls = items.compactMap { $0.lastResolvedURL ?? BookmarkStore.shared.resolveBookmark($0.bookmarkData) }
        guard !urls.isEmpty else {
            showToastMessage("Could not resolve file paths")
            return
        }
        BookmarkStore.shared.copyPaths(urls)
        showToastMessage(urls.count == 1 ? "Path copied to clipboard" : "Paths copied to clipboard")
    }
    
    private func copyFilename(for item: QuickItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(item.effectiveDisplayName, forType: .string)
        showToastMessage("Filename copied to clipboard")
    }
    
    private func editLabel(for item: QuickItem) {
        inlineEditingID = item.id
        editingText = item.customLabel ?? ""
    }
    
    private func clearLabel(for item: QuickItem) {
        appConfig.updateItemLabel(item.id, label: nil)
        showToastMessage("Label cleared")
    }
    
    private func customizeAppearance(for item: QuickItem) {
        itemToCustomize = item
        showingCustomizationSheet = true
    }
    
    private func resetFinderIcon(for item: QuickItem) {
        FolderCustomizationService.shared.resetFinderIcon(for: item) { success in
            if success {
                // Also reset tile appearance
                if let index = appConfig.items.firstIndex(where: { $0.id == item.id }) {
                    appConfig.items[index].tileAppearance = nil
                    appConfig.saveConfiguration()
                    
                    // Clear thumbnail cache
                    if let cacheKey = FolderCustomizationService.shared.generateCustomTileCacheKey(for: item) {
                        ThumbnailCache.shared.clearCachedThumbnail(cacheKey: cacheKey)
                    }
                }
                showToastMessage("Finder icon reset")
            } else {
                showToastMessage("Failed to reset Finder icon")
            }
        }
    }
    
    private func resolveItemURL(_ item: QuickItem) -> URL? {
        if let cachedURL = item.lastResolvedURL,
           FileManager.default.fileExists(atPath: cachedURL.path) {
            return cachedURL
        }
        
        return BookmarkStore.shared.resolveBookmark(item.bookmarkData)
    }
    
    // MARK: - Keyboard Shortcuts
    
    private func switchToGroup(index: Int) {
        guard index < appConfig.groups.count else { return }
        let group = appConfig.groups[index]
        appConfig.currentGroupID = group.id
        appConfig.clearSelection()
        showToastMessage("Switched to \(group.name)")
    }
    
    private func handleMenuAction(_ action: TileMenuAction, anchorItem: QuickItem) { // TileMenuAction is shimmed
        let selected = appConfig.selectedItemObjects
        switch action {
        case .open:
            if selected.count <= 1 {
                openItem(anchorItem)
            } else {
                selected.forEach { openItem($0) }
            }
        case .reveal:
            if selected.count <= 1 {
                revealItem(anchorItem)
            } else {
                selected.forEach { revealItem($0) }
            }
        case .openWith:
            openWith(selected.isEmpty ? [anchorItem] : selected)
        case .copyPath:
            if selected.count <= 1 {
                copyPath(for: anchorItem)
            } else {
                copyPaths(for: selected)
            }
        case .renameLabel:
            guard selected.count == 1 else { return }
            editLabel(for: anchorItem)
        case .remove:
            let items = selected.isEmpty ? [anchorItem] : selected
            confirmRemove(items: items)
        }
    }
    
    private func moveSelectedToTrash() {
        let selectedItems = appConfig.selectedItemObjects
        guard !selectedItems.isEmpty else { return }
        
        let urls = selectedItems.compactMap { resolveItemURL($0) }
        guard !urls.isEmpty else {
            showToastMessage("No valid files to move to trash")
            return
        }
        
        FileMoveService.shared.moveToTrash(urls) { success in
            DispatchQueue.main.async {
                if success {
                    // Remove items from QuickFolder after successful trash
                    appConfig.removeItems(selectedItems)
                    showToastMessage("Moved \(selectedItems.count) item\(selectedItems.count == 1 ? "" : "s") to Trash")
                } else {
                    // If moving to trash fails, offer to remove bookmarks only
                    self.confirmRemove(items: selectedItems)
                }
            }
        }
    }
    
    private func triggerMoveToFlow() {
        let selectedItems = appConfig.selectedItemObjects
        guard !selectedItems.isEmpty else { return }
        
        if selectedItems.count == 1 {
            // Single item - show move menu directly
            showMoveMenu(for: selectedItems[0])
        } else {
            // Multiple items - show confirmation then move all
            showMultiItemMoveConfirmation(items: selectedItems)
        }
    }
    
    private func showMoveMenu(for item: QuickItem) {
        let menu = NSMenu()
        
        // Add recent destinations
        let recentDestinations = appConfig.fetchRecentDestinationsSorted()
        
        for destination in recentDestinations {
            let menuItem = NSMenuItem(
                title: destination.name,
                action: #selector(MenuActionHandler.moveToRecentDestination(_:)),
                keyEquivalent: ""
            )
            menuItem.representedObject = MoveDestination.recent(destination)
            // Route target to helper that exposes @objc selectors via closures
            let handler = MenuActionHandler(
                moveToRecent: { destination in _moveToRecentDestination(destination) },
                chooseDestination: { item in _chooseDestinationForMove(item) }
            )
            objc_setAssociatedObject(menuItem, &Self.menuActionHandlerKey, handler, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            menuItem.target = handler
            menu.addItem(menuItem)
        }
        
        if !recentDestinations.isEmpty {
            menu.addItem(.separator())
        }
        
        // Add "Choose..." option
        let chooseItem = NSMenuItem(
            title: "Choose…",
            action: #selector(MenuActionHandler.chooseDestinationForMove(_:)),
            keyEquivalent: ""
        )
        chooseItem.representedObject = item
        let chooseHandler = MenuActionHandler(
            moveToRecent: { destination in _moveToRecentDestination(destination) },
            chooseDestination: { item in _chooseDestinationForMove(item) }
        )
        objc_setAssociatedObject(chooseItem, &Self.menuActionHandlerKey, chooseHandler, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        chooseItem.target = chooseHandler
        menu.addItem(chooseItem)
        
        // Show menu at cursor
        if let event = NSApp.currentEvent {
            NSMenu.popUpContextMenu(menu, with: event, for: NSApp.keyWindow?.contentView ?? NSView())
        }
    }
    
    private func showMultiItemMoveConfirmation(items: [QuickItem]) {
        let alert = NSAlert()
        alert.messageText = "Move \(items.count) Items"
        alert.informativeText = "Choose a destination folder to move all selected items."
        alert.addButton(withTitle: "Choose Destination…")
        alert.addButton(withTitle: "Cancel")
        
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            chooseDestinationAndMove(items: items)
        }
    }
    
    // These selectors must be exposed to Objective-C for NSMenuItem actions.
    // Use a tiny ObjC-bridged helper that forwards actions via closures.
    private static var menuActionHandlerKey: UInt8 = 0
    final class MenuActionHandler: NSObject {
        private let moveToRecent: (NSMenuItem) -> Void
        private let chooseDestination: (NSMenuItem) -> Void

        init(moveToRecent: @escaping (NSMenuItem) -> Void,
             chooseDestination: @escaping (NSMenuItem) -> Void) {
            self.moveToRecent = moveToRecent
            self.chooseDestination = chooseDestination
        }

        @objc func moveToRecentDestination(_ sender: NSMenuItem) { moveToRecent(sender) }
        @objc func chooseDestinationForMove(_ sender: NSMenuItem) { chooseDestination(sender) }
    }

    // Backing implementations used by the ObjC-facing helpers
    fileprivate func _moveToRecentDestination(_ sender: NSMenuItem) {
        guard let moveDestination = sender.representedObject as? MoveDestination,
              case .recent(let destination) = moveDestination else { return }
        let selectedItems = appConfig.selectedItemObjects
        guard !selectedItems.isEmpty else { return }
        appConfig.updateRecentDestinationUsage(uniqueID: destination.uniqueID)
        performMove(items: selectedItems, to: destination.folderBookmark, destinationName: destination.name)
    }

    fileprivate func _chooseDestinationForMove(_ sender: NSMenuItem) {
        guard let item = sender.representedObject as? QuickItem else { return }
        chooseDestinationAndMove(items: [item])
    }
    
    private func chooseDestinationAndMove(items: [QuickItem]) {
        let panel = NSOpenPanel()
        panel.title = "Choose Destination"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        
        panel.begin { (response: NSApplication.ModalResponse) in
            guard response == .OK, let destinationURL = panel.urls.first else { return }
            
            // Create bookmark for destination
            guard let bookmark = BookmarkStore.shared.createBookmark(for: destinationURL) else {
                showToastMessage("Failed to access destination folder")
                return
            }
            
            // Add to recent destinations
            appConfig.addRecentDestination(bookmark: bookmark, name: destinationURL.lastPathComponent)
            
            // Perform move
            performMove(items: items, to: bookmark, destinationName: destinationURL.lastPathComponent)
        }
    }
    
    private func performMove(items: [QuickItem], to destinationBookmark: Data, destinationName: String) {
        // Resolve destination URL
        guard let destinationURL = withSecurityScope(bookmark: destinationBookmark, operation: { $0 }) else {
            showToastMessage("Cannot access destination folder")
            return
        }
        
        let moveService = FileMoveService.shared
        var successCount = 0
        var failureCount = 0
        let totalCount = items.count
        
        let group = DispatchGroup()
        
        for item in items {
            guard let sourceURL = resolveItemURL(item) else {
                failureCount += 1
                continue
            }
            
            group.enter()
            
            // Check for collision first
            if moveService.checkForCollision(fileName: sourceURL.lastPathComponent, in: destinationURL) {
                // Show collision alert
                DispatchQueue.main.async {
                    FileMoveService.showCollisionAlert(fileName: sourceURL.lastPathComponent) { resolution in
                        self.performSingleMove(
                            item: item,
                            sourceURL: sourceURL,
                            destinationURL: destinationURL,
                            resolution: resolution
                        ) { success in
                            if success { successCount += 1 } else { failureCount += 1 }
                            group.leave()
                        }
                    }
                }
            } else {
                // No collision, proceed with move
                performSingleMove(
                    item: item,
                    sourceURL: sourceURL,
                    destinationURL: destinationURL,
                    resolution: .keepBoth
                ) { success in
                    if success { successCount += 1 } else { failureCount += 1 }
                    group.leave()
                }
            }
        }
        
        group.notify(queue: .main) {
            // Show result toast
            if failureCount == 0 {
                self.showToastMessage("Moved \(successCount) item\(successCount == 1 ? "" : "s") to \(destinationName)")
            } else if successCount == 0 {
                self.showToastMessage("Failed to move items")
            } else {
                self.showToastMessage("Moved \(successCount)/\(totalCount) items to \(destinationName)")
            }
            
            // Refresh file change monitor
            FileChangeMonitor.shared.refreshItems(items)
        }
    }
    
    private func performSingleMove(
        item: QuickItem,
        sourceURL: URL,
        destinationURL: URL,
        resolution: CollisionResolution,
        completion: @escaping (Bool) -> Void
    ) {
        FileMoveService.shared.moveFile(
            from: sourceURL,
            to: destinationURL,
            resolution: resolution
        ) { result in
            DispatchQueue.main.async {
                switch result {
                case .success(let newURL):
                    // Update item bookmark
                    var updatedItem = item
                    if FileMoveService.shared.updateItemBookmark(&updatedItem, newURL: newURL) {
                        appConfig.updateItem(updatedItem)
                        completion(true)
                    } else {
                        completion(false)
                    }
                    
                case .failure(_):
                    completion(false)
                    
                case .collision(_):
                    // This shouldn't happen as we handle collisions above
                    completion(false)
                }
            }
        }
    }
    
    private func addDesktop() {
        let desktopURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
        addURL(desktopURL)
    }
    
    private func addDownloads() {
        let downloadsURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
        addURL(downloadsURL)
    }
    
    private func pickFolder() {
        let panel = NSOpenPanel()
        panel.title = "Add to QuickFolder"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        
        panel.begin { (response: NSApplication.ModalResponse) in
            guard response == .OK else { return }
            
            for url in panel.urls {
                addURL(url)
            }
        }
    }
    
    private func addURL(_ url: URL) {
        guard appConfig.items.count < 16 else {
            showToastMessage("Limit reached in v0.1 (16 items)")
            return
        }
        
        guard let bookmarkData = BookmarkStore.shared.createBookmark(for: url) else {
            showToastMessage("Failed to add item")
            return
        }
        
        let item = QuickItem(
            displayName: url.lastPathComponent,
            bookmarkData: bookmarkData,
            resolvedURL: url
        )
        
        if appConfig.isDuplicate(item) != nil {
            showToastMessage("Already added")
            return
        }
        
        if appConfig.addItem(item) {
            triggerPanelPulse()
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

struct ItemTileView: View {
    let item: QuickItem
    let isSelected: Bool
    let isHovered: Bool
    let isDragged: Bool
    @EnvironmentObject var appConfig: AppConfig
    @EnvironmentObject var accessibilityService: AccessibilityService
    @StateObject private var healthMonitor = BookmarkHealthMonitor.shared
    @State private var thumbnail: NSImage?
    @State private var isLoadingThumbnail = false
    
    var body: some View {
        let tileSize = appConfig.computedTileSize
        let bgColor = backgroundColorForState()
        let nsBg = bgColor.nsColor
        VStack(spacing: 6) {
            // Icon/Thumbnail with loading state
            ZStack {
                // Wrap in SwiftUI.Group to avoid Models/Group name conflict
                SwiftUI.Group {
                    if let thumbnail = thumbnail {
                        Image(nsImage: thumbnail)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } else if isLoadingThumbnail {
                        Image(systemName: "doc")
                            .font(.system(size: 32))
                            .foregroundColor(.secondary)
                            .overlay(
                                ProgressView()
                                    .scaleEffect(0.5)
                                    .offset(x: 16, y: -16)
                            )
                    } else {
                        Image(systemName: "doc")
                            .font(.system(size: 32))
                            .foregroundColor(.secondary)
                    }
                }
                .frame(width: tileSize * 0.6, height: tileSize * 0.6)
                
                // Health status badges
                healthStatusBadge
                
                // Top-left informative badges
                VStack { topLeftBadges; Spacer() }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(4)
            }
            
            // Filename
            Text(item.effectiveDisplayName)
                .font(.caption)
                .foregroundStyle(Color(AccessibleText.labelColor(for: nsBg)))
                .lineLimit(appConfig.computedLabelLineLimit)
                .truncationMode(.middle)
                .frame(maxWidth: appConfig.computedTileSize - 8)
        }
        .frame(width: tileSize, height: tileSize)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(backgroundColorForState())
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color(NSColor.separatorColor).opacity(AccessibleText.outlineOpacity(for: nsBg)), lineWidth: 1)
        )
        .scaleEffect(accessibilityService.scaleEffect(isHovered: isHovered, isDragged: isDragged))
        .opacity(accessibilityService.opacityEffect(isHovered: isHovered, isDragged: isDragged))
        .shadow(color: isDragged ? .black.opacity(0.3) : .clear, radius: isDragged ? 8 : 0, x: 0, y: isDragged ? 4 : 0)
        .animation(accessibilityService.hoverAnimation(isHovered), value: isHovered)
        .animation(accessibilityService.animation(isDragged), value: isDragged)
        .overlay(
            // Badges overlay
            VStack {
                HStack {
                    Spacer()
                    
                    VStack(spacing: 2) {
                        // NEW badge
                        if item.isNew {
                            Text("NEW")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                                .background(accessibilityService.contrastAdjustedColor(.red), in: Capsule())
                                .accessibilityLabel(accessibilityService.badgeAccessibilityLabel(for: .new))
                        }
                        
                        // Custom Finder icon badge
                        if item.hasCustomFinderIcon {
                            Text("Custom")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                                .background(accessibilityService.contrastAdjustedColor(.blue), in: Capsule())
                                .help("Custom Finder icon applied")
                        }
                    }
                }
                Spacer()
            }
            .padding(4)
        )
        .onAppear {
            loadThumbnail()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityService.tileAccessibilityLabel(for: item))
        .accessibilityHint(accessibilityService.tileAccessibilityHint(for: item))
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isSelected ? "Selected" : "")
    }
    
    @ViewBuilder
    private var healthStatusBadge: some View {
        if let healthInfo = healthMonitor.healthStatus[item.id] {
            VStack {
                HStack {
                    Spacer()
                    
                    // Wrap in SwiftUI.Group to avoid symbol collision with Models/Group
                    SwiftUI.Group {
                        switch healthInfo.health {
                        case .needsRelocation:
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(accessibilityService.contrastAdjustedColor(.orange))
                                .background(Circle().fill(.white))
                                .help("File needs relocation")
                                .accessibilityLabel(accessibilityService.badgeAccessibilityLabel(for: .needsRelocation))
                        case .iCloudDownloading:
                            ProgressView()
                                .scaleEffect(0.6)
                                .background(Circle().fill(.white))
                                .help("Downloading from iCloud...")
                                .accessibilityLabel(accessibilityService.badgeAccessibilityLabel(for: .iCloudDownloading))
                        case .healthy:
                            EmptyView()
                        case .missing:
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(accessibilityService.contrastAdjustedColor(.red))
                                .background(Circle().fill(.white))
                                .help("File missing")
                                .accessibilityLabel(accessibilityService.badgeAccessibilityLabel(for: .missing))
                        }
                    }
                    .font(.system(size: 12))
                }
                Spacer()
            }
            .padding(4)
        }
    }
    
    private func backgroundColorForState() -> Color {
        let baseColor: Color
        if isDragged {
            baseColor = Color.tileBackground(appConfig.theme).opacity(0.8)
        } else if isSelected {
            baseColor = Color.accentColor.opacity(0.1)
        } else if isHovered {
            baseColor = Color.tileHover(appConfig.theme)
        } else {
            baseColor = Color.tileBackground(appConfig.theme)
        }
        return accessibilityService.contrastAdjustedColor(baseColor)
    }
    
    private func loadThumbnail() {
        // Show loading state
        isLoadingThumbnail = true
        
        // Use the new thumbnail cache
        ThumbnailCache.shared.getThumbnail(for: item) { image in
            DispatchQueue.main.async {
                self.thumbnail = image
                self.isLoadingThumbnail = false
            }
        }
    }
    
    // Tooltip with path and modification date
    private func gridTileHelpText(for item: QuickItem) -> String {
        guard let url = BookmarkStore.shared.url(for: item) else { return item.displayName }
        let path = url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
        var parts: [String] = [path]
        if let values = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
           let mod = values.contentModificationDate {
            let df = DateFormatter()
            df.dateStyle = .medium
            df.timeStyle = .short
            parts.append("Updated \(df.string(from: mod))")
        }
        return parts.joined(separator: " — ")
    }
    
    // Top-left badges for folder/app/alias
    @ViewBuilder
    private var topLeftBadges: some View {
        if let url = BookmarkStore.shared.url(for: item) {
            let isFolder = url.hasDirectoryPath
            let isApp = url.pathExtension.lowercased() == "app"
            let isAliasOrSymlink: Bool = {
                if let vals = try? url.resourceValues(forKeys: [.isSymbolicLinkKey]), vals.isSymbolicLink == true { return true }
                return (try? url.resourceValues(forKeys: [.isAliasFileKey]))?.isAliasFile == true
            }()
            HStack(spacing: 2) {
                if isFolder {
                    Image(systemName: "folder.fill").font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .help("Folder")
                } else if isApp {
                    Image(systemName: "app.dashed").font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .help("Application Bundle")
                }
                if isAliasOrSymlink {
                    Image(systemName: "link").font(.system(size: 9))
                        .foregroundColor(.secondary)
                        .help("Alias / Symlink")
                }
                Spacer()
            }
        }
    }
}

// Key handling extension
extension View {
    func onKeyDown(perform action: @escaping (NSEvent) -> Bool) -> some View {
        background(KeyEventHandlingView(onKeyDown: action))
    }
}

struct KeyEventHandlingView: NSViewRepresentable {
    let onKeyDown: (NSEvent) -> Bool
    
    func makeNSView(context: Context) -> NSView {
        let view = KeyHandlingView()
        view.onKeyDown = onKeyDown
        return view
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {}
}

class KeyHandlingView: NSView {
    var onKeyDown: ((NSEvent) -> Bool)?
    
    override var acceptsFirstResponder: Bool { true }
    
    override func keyDown(with event: NSEvent) {
        if let onKeyDown = onKeyDown, onKeyDown(event) {
            return
        }
        super.keyDown(with: event)
    }
}