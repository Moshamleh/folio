import AppKit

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