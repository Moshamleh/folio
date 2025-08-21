import AppKit

enum WindowLocator {
    static func ensureOnScreen(_ window: NSWindow) {
        guard let screen = window.screen ?? NSScreen.main else { return }
        let visible = screen.visibleFrame.insetBy(dx: 16, dy: 16)
        var frame = window.frame
        if !visible.intersects(frame) || frame.width < 200 || frame.height < 200 {
            let size = NSSize(
                width: max(480, min(frame.width, visible.width)),
                height: max(360, min(frame.height, visible.height))
            )
            let origin = NSPoint(
                x: visible.midX - size.width/2,
                y: visible.midY - size.height/2
            )
            frame = NSRect(origin: origin, size: size)
            window.setFrame(frame, display: true, animate: true)
        }
    }
    
    static func centerOnScreen(_ window: NSWindow) {
        guard let screen = window.screen ?? NSScreen.main else { return }
        let visible = screen.visibleFrame.insetBy(dx: 16, dy: 16)
        let size = window.frame.size
        let origin = NSPoint(x: visible.midX - size.width/2, y: visible.midY - size.height/2)
        window.setFrameOrigin(origin)
    }
}

// Diagnostics: App health checks and activation helpers
enum AppHealthCheck {
    static func dumpWindows(_ tag: String) {
        let list = NSApp.windows.map { w in
            "[\(w.windowNumber)] vis:\(w.isVisible) key:\(NSApp.keyWindow == w) title:'\(w.title)' frame:\(NSStringFromRect(w.frame)) level:\(w.level.rawValue)"
        }.joined(separator: "\n")
        AppLog.info("WIN DUMP (\(tag))\n\(list)")
    }
    static func ensureActivation() {
        if NSApp.activationPolicy() != .regular {
            AppLog.error("ActivationPolicy is not .regular — forcing .regular")
            NSApp.setActivationPolicy(.regular)
        }
        NSApp.activate(ignoringOtherApps: true)
    }
}

