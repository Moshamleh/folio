import Foundation
import OSLog
import AppKit
import Darwin

enum AppLog {
    private static let logger = Logger(subsystem: "com.grm.quickfolder", category: "app")
    static func debug(_ message: String) {
        logger.debug("\(message, privacy: .public)")
    }
    static func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
    }
    static func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
    }
    static func error(_ message: String, error: Error) {
        logger.error("\(message, privacy: .public) — \(String(describing: error), privacy: .public)")
    }
}

// Diagnostics helper colocated to ensure it's compiled into the target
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

// MARK: - Performance marks and harness (co-located to ensure compilation)

enum PerfMarks {
    static let log = OSLog(subsystem: "com.grm.quickfolder", category: "perf")
    private static let logger = Logger(subsystem: "com.grm.quickfolder", category: "perf")

    @discardableResult
    static func begin(_ name: StaticString) -> OSSignpostID {
        let id = OSSignpostID(log: log)
        os_signpost(.begin, log: log, name: name, signpostID: id)
        return id
    }

    static func end(_ id: OSSignpostID?, _ name: StaticString) {
        guard let id = id else { return }
        os_signpost(.end, log: log, name: name, signpostID: id)
    }

    static func info(_ message: String) { logger.log("\(message, privacy: .public)") }
}

extension PerfHarness {
    static func cmdPaletteOpenBegin() {
        cmdPaletteT0 = .now()
        cmdPaletteSpid = PerfMarks.begin("PaletteOpen")
        PerfMarks.info("PERF CmdPaletteOpen: start")
    }
    static func cmdPaletteOpenEnd() {
        guard let t0 = cmdPaletteT0 else { return }
        let ms = Double(DispatchTime.now().uptimeNanoseconds - t0.uptimeNanoseconds) / 1_000_000.0
        PerfMarks.end(cmdPaletteSpid, "PaletteOpen")
        PerfMarks.info("PERF CmdPaletteOpenMs: \(Int(ms.rounded()))")
        cmdPaletteT0 = nil
        cmdPaletteSpid = nil
    }
}

enum PerfHarness {
    private static var enabled: Bool = (ProcessInfo.processInfo.environment["QFPERF"] == "1")
    private static var coldStartT0: DispatchTime?
    private static var coldStartDone = false
    private static var panelT0: DispatchTime?
    private static var observersInstalled = false
    private static var coldSpid: OSSignpostID?
    private static var panelSpid: OSSignpostID?
    private static var cmdPaletteT0: DispatchTime?
    private static var cmdPaletteSpid: OSSignpostID?
    private static var servicesT0: DispatchTime?
    private static var servicesSpid: OSSignpostID?
    private static var spotlightT0: DispatchTime?
    private static var spotlightSpid: OSSignpostID?

    static func appLaunchBeginIfEnabled() {
        guard enabled else { return }
        if coldStartT0 == nil { coldStartT0 = .now() }
        coldSpid = PerfMarks.begin("ColdStart")
    }

    static func firstPaintReached() {
        guard enabled, !coldStartDone else { return }
        coldStartDone = true
        let elapsedMs: Double
        if let t0 = coldStartT0 { elapsedMs = (Double(DispatchTime.now().uptimeNanoseconds - t0.uptimeNanoseconds) / 1_000_000.0) } else { elapsedMs = -1 }
        PerfMarks.end(coldSpid, "ColdStart")
        PerfMarks.info("PERF ColdStartMs: \(Int(elapsedMs.rounded()))")

        if !observersInstalled {
            observersInstalled = true
            NotificationCenter.default.addObserver(forName: .panelShown, object: nil, queue: .main) { _ in
                if let t0 = panelT0 {
                    let ms = Double(DispatchTime.now().uptimeNanoseconds - t0.uptimeNanoseconds) / 1_000_000.0
                    PerfMarks.end(panelSpid, "PanelOpen")
                    PerfMarks.info("PERF PanelOpenMs: \(Int(ms.rounded()))")
                    panelT0 = nil
                    panelSpid = nil
                }
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            if let w = AppWindowProvider.mainWindow, w.isVisible {
                w.orderOut(nil)
                StatusBarManager.shared.isVisible = false
            }
            panelT0 = .now()
            panelSpid = PerfMarks.begin("PanelOpen")
            StatusBarManager.shared.toggleMainWindow()
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            let mb = currentProcessResidentMB()
            PerfMarks.info("PERF IdleMB: \(mb)")
        }
        
        // When in perf mode, measure Cmd+K open automatically as well
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            guard enabled else { return }
            // Open palette; CommandPaletteView will end the metric on focus
            cmdPaletteOpenBegin()
            NotificationCenter.default.post(name: .openCommandPalette, object: nil)
        }

        // Kick off initial Spotlight reindex (one-shot in perf mode, measured)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            guard enabled else { return }
            PerfHarness.spotlightReindexBegin()
            NotificationCenter.default.post(name: .performSpotlightReindex, object: nil)
            PerfHarness.spotlightReindexEnd()
        }
    }

    static func currentProcessResidentMB() -> Int {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        let kerr: kern_return_t = withUnsafeMutablePointer(to: &info) { infoPtr in
            infoPtr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), intPtr, &count)
            }
        }
        if kerr == KERN_SUCCESS {
            let bytes = info.resident_size
            return Int((bytes + 1024 * 1024 - 1) / (1024 * 1024))
        } else {
            return -1
        }
    }
}

// Simple helpers so UI can mark panel open without touching internals
extension PerfHarness {
    static func panelOpenBegin() {
        panelT0 = .now()
        panelSpid = PerfMarks.begin("PanelOpen")
    }
    static func panelOpenEnd() {
        guard let t0 = panelT0 else { return }
        let ms = Double(DispatchTime.now().uptimeNanoseconds - t0.uptimeNanoseconds) / 1_000_000.0
        PerfMarks.end(panelSpid, "PanelOpen")
        PerfMarks.info("PERF PanelOpenMs: \(Int(ms.rounded()))")
        panelT0 = nil
        panelSpid = nil
    }
}

extension PerfHarness {
    static func servicesBegin() {
        servicesT0 = .now()
        servicesSpid = PerfMarks.begin("ServicesReceive")
        PerfMarks.info("PERF Services: start")
    }
    static func servicesEnd() {
        guard let t0 = servicesT0 else { return }
        let ms = Double(DispatchTime.now().uptimeNanoseconds - t0.uptimeNanoseconds) / 1_000_000.0
        PerfMarks.end(servicesSpid, "ServicesReceive")
        PerfMarks.info("PERF ServicesMs: \(Int(ms.rounded()))")
        servicesT0 = nil
        servicesSpid = nil
    }
}

extension PerfHarness {
    static func spotlightReindexBegin() {
        spotlightT0 = .now()
        spotlightSpid = PerfMarks.begin("SpotlightReindex")
    }
    static func spotlightReindexEnd() {
        guard let t0 = spotlightT0 else { return }
        let ms = Double(DispatchTime.now().uptimeNanoseconds - t0.uptimeNanoseconds) / 1_000_000.0
        PerfMarks.end(spotlightSpid, "SpotlightReindex")
        PerfMarks.info("PERF SpotlightIndexMs: \(Int(ms.rounded()))")
        spotlightT0 = nil
        spotlightSpid = nil
    }
}

extension Notification.Name {
    static let panelShown = Notification.Name("QF_PanelShown")
    static let openCommandPalette = Notification.Name("QF_OpenCommandPalette")
    static let spotlightApplyChange = Notification.Name("QF_SpotlightApplyChange")
    static let performSpotlightReindex = Notification.Name("QF_PerformSpotlightReindex")
    static let showPreferences = Notification.Name("QF_ShowPreferences")
}
