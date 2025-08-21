import OSLog

enum Perf {
    static let log = OSLog(subsystem: "com.grm.quickfolder", category: "perf")
    static let panel = OSSignpostID(log: log)
    static let palette = OSSignpostID(log: log)

    static func beginPanelOpen() { os_signpost(.begin, log: log, name: "PanelOpen", signpostID: panel) }
    static func endPanelOpen()   { os_signpost(.end,   log: log, name: "PanelOpen", signpostID: panel) }
    static func beginPaletteOpen(){ os_signpost(.begin, log: log, name: "PaletteOpen", signpostID: palette) }
    static func endPaletteOpen()  { os_signpost(.end,   log: log, name: "PaletteOpen", signpostID: palette) }
}