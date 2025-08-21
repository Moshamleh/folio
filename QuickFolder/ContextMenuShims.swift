import SwiftUI
import AppKit

// Shim types to satisfy references if the original files are not part of the target.
// If the project later includes the original source files, you should remove this file
// to avoid duplicate type definitions.

// MARK: - TileMenuAction
enum TileMenuAction {
    case open
    case reveal
    case openWith
    case copyPath
    case renameLabel
    case remove
}

// MARK: - RightClickMenuHost
struct RightClickMenuHost: NSViewRepresentable {
    let itemID: UUID
    let selectionProvider: () -> Set<UUID>
    let onPrepare: (UUID) -> Void
    let onAction: (TileMenuAction) -> Void
    
    func makeNSView(context: Context) -> NSView {
        let v = HostView()
        v.configure(itemID: itemID, selectionProvider: selectionProvider, onPrepare: onPrepare, onAction: onAction)
        return v
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {
        if let v = nsView as? HostView {
            v.configure(itemID: itemID, selectionProvider: selectionProvider, onPrepare: onPrepare, onAction: onAction)
        }
    }
    
    final class HostView: NSView {
        private var itemID: UUID!
        private var selectionProvider: (() -> Set<UUID>)!
        private var onPrepare: ((UUID) -> Void)!
        private var onAction: ((TileMenuAction) -> Void)!
        
        func configure(itemID: UUID,
                       selectionProvider: @escaping () -> Set<UUID>,
                       onPrepare: @escaping (UUID) -> Void,
                       onAction: @escaping (TileMenuAction) -> Void) {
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
            menu.addItem(openWith)
            
            let copy = NSMenuItem(title: isMulti ? "Copy Paths" : "Copy Path", action: #selector(handleCopyPath), keyEquivalent: "c")
            copy.keyEquivalentModifierMask = [.command]
            menu.addItem(copy)
            
            let rename = NSMenuItem(title: "Rename Label", action: #selector(handleRename), keyEquivalent: "l")
            rename.keyEquivalentModifierMask = [.command]
            rename.isEnabled = !isMulti
            menu.addItem(rename)
            
            menu.addItem(NSMenuItem.separator())
            let remove = NSMenuItem(title: isMulti ? "Remove \(selected.count) Items" : "Remove from QuickFolder", action: #selector(handleRemove), keyEquivalent: "\u{8}") // delete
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

// MARK: - InlineLabelEditor
struct InlineLabelEditor: View {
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