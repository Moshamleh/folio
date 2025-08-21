import AppKit
import Carbon

final class HotkeyManager {
    static let shared = HotkeyManager()
    private var globalMonitor: Any?
    private var lastCmdKAt: DispatchTime? // debounce guard
    private var carbonHotkeys: [EventHotKeyRef?] = []
    
    var isReceivingEvents: Bool { globalMonitor != nil }
    
    func start() {
        stop()
        // Global monitor (doesn't steal focus). Works even when app is not frontmost.
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] e in
            self?.handle(e)
        }
        registerCarbonHotkeys()
    }
    
    func stop() {
        if let m = globalMonitor {
            NSEvent.removeMonitor(m)
            globalMonitor = nil
        }
        unregisterCarbonHotkeys()
    }
    
    private func handle(_ e: NSEvent) {
        guard e.modifierFlags.contains(.command) else { return }
        switch e.charactersIgnoringModifiers?.lowercased() {
        case "0":
            DispatchQueue.main.async { StatusBarManager.shared.toggleMainWindow() }
        case "f":
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .focusSearchField, object: nil)
                // Back-compat broadcast
                NotificationCenter.default.post(name: .focusSearch, object: nil)
            }
        case "k":
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                // Debounce: ignore events within 200ms of last ⌘K
                let now = DispatchTime.now()
                if let last = self.lastCmdKAt {
                    let deltaMs = Double(now.uptimeNanoseconds - last.uptimeNanoseconds) / 1_000_000.0
                    if deltaMs < 200 { return }
                }
                self.lastCmdKAt = now
                // Perf: mark palette open begin
                PerfHarness.cmdPaletteOpenBegin()
                // Toggle palette via notification (UI handles presentation)
                NotificationCenter.default.post(name: .openCommandPalette, object: nil)
            }
        case "n":
            DispatchQueue.main.async { StatusBarManager.shared.newFileAction() }
        case "o":
            DispatchQueue.main.async { StatusBarManager.shared.openDialog() }
        default:
            break
        }
    }
    // MARK: - Carbon hotkeys
    private func registerCarbonHotkeys() {
        unregisterCarbonHotkeys()
        let app = AppConfig.shared
        for (index, binding) in app.hotkeys.prefix(10).enumerated() {
            if let ref = registerHotkey(binding, id: UInt32(1000 + index)) {
                carbonHotkeys.append(ref)
            }
        }
    }
    
    private func unregisterCarbonHotkeys() {
        for ref in carbonHotkeys { if let r = ref { UnregisterEventHotKey(r) } }
        carbonHotkeys.removeAll()
    }
    
    private func registerHotkey(_ binding: HotkeyBinding, id: UInt32) -> EventHotKeyRef? {
        // keyCombo format: "opt+1" etc. For now, only opt+1..9
        guard let key = binding.keyCombo.split(separator: "+").last,
              let digit = key.first, let vk = keyCodeForDigit(digit) else { return nil }
        let mods: UInt32 = UInt32(optionKey)
        var eventHotKey: EventHotKeyRef? = nil
        let eventHotKeyID = EventHotKeyID(signature: fourCC("QFHK"), id: id)
        let status = RegisterEventHotKey(UInt32(vk), mods, eventHotKeyID, GetEventDispatcherTarget(), 0, &eventHotKey)
        if status == noErr { return eventHotKey } else { return nil }
    }
    
    private func fourCC(_ s: String) -> OSType {
        var result: UInt32 = 0
        for scalar in s.unicodeScalars { result = (result << 8) + scalar.value }
        return OSType(result)
    }
    
    private func keyCodeForDigit(_ ch: Character) -> Int? {
        switch ch {
        case "0": return 29
        case "1": return 18
        case "2": return 19
        case "3": return 20
        case "4": return 21
        case "5": return 23
        case "6": return 22
        case "7": return 26
        case "8": return 28
        case "9": return 25
        default: return nil
        }
    }
}

extension Notification.Name {
    static let focusSearchField = Notification.Name("QF_FocusSearchField")
}