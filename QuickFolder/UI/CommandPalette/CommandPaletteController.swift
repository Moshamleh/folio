import AppKit
import SwiftUI

final class CommandPaletteController {
    static let shared = CommandPaletteController()
    private var panel: NSPanel?

    var isVisible: Bool { panel?.isVisible == true }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 120),
            styleMask: [.titled, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = true
        panel.level = .floating
        panel.collectionBehavior = [.transient, .moveToActiveSpace]
        let host = NSHostingView(rootView: CommandPaletteView { [weak self] in self?.dismiss() })
        host.frame = NSRect(x: 0, y: 0, width: 640, height: 120)
        panel.contentView = host
        return panel
    }

    func present() {
        if panel == nil { panel = makePanel() }
        guard let panel else { return }
        // Center and show; if already created but not key, bring to front
        if panel.parent == nil {
            if let screen = NSScreen.main {
                let frame = screen.visibleFrame
                let w: CGFloat = 640, h: CGFloat = 120
                let rect = NSRect(x: frame.midX - w/2, y: frame.midY - h/2, width: w, height: h)
                panel.setFrame(rect, display: false)
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func dismiss() {
        panel?.orderOut(nil)
    }
}