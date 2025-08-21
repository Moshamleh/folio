import SwiftUI
import AppKit

// Global window provider for capturing the main window
final class AppWindowProvider {
    static var mainWindow: NSWindow?
}

// Window configuration helper
class WindowConfigurator: ObservableObject {
    static let shared = WindowConfigurator()
    
    private init() {}
    
    func configureWindow(_ window: NSWindow, appConfig: AppConfig) {
        // Configure window as floating panel
        window.level = appConfig.pinned ? .floating : .normal
        // Spaces behavior
        if appConfig.showOnAllSpaces {
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        } else {
            window.collectionBehavior = [.fullScreenAuxiliary]
        }
        
        // Style the window
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.styleMask.insert(.fullSizeContentView)
        window.isMovableByWindowBackground = true
        window.backgroundColor = .clear
        
        // Set corner radius
        window.contentView?.wantsLayer = true
        window.contentView?.layer?.cornerRadius = 22
        window.contentView?.layer?.masksToBounds = true
        
        // Add shadow
        window.hasShadow = true
        
        // Set initial position and size
        setupWindowFrame(window, appConfig: appConfig)
        
        // Safety: make sure the window is on-screen on first config
        ensureOnScreen(window)
        
        // Capture and identify main window
        window.identifier = NSUserInterfaceItemIdentifier("main")
        AppWindowProvider.mainWindow = window
        AppLog.info("Captured main window: \(NSStringFromRect(window.frame))")
        
        // Add observers for edge snapping and position saving
        setupWindowObservers(window, appConfig: appConfig)
        
        // Bring to front by default when configured, with gentle fade (once per launch)
        AppHealthCheck.ensureActivation()
        if !AppConfig.shared.hasPerformedInitialShow {
            AppConfig.shared.hasPerformedInitialShow = true
            window.alphaValue = 0.0
            window.makeKeyAndOrderFront(nil)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                window.animator().alphaValue = 1.0
            }
        } else {
            window.makeKeyAndOrderFront(nil)
        }
        AppHealthCheck.dumpWindows("after capture")
    }
    
    private func setupWindowFrame(_ window: NSWindow, appConfig: AppConfig) {
        let windowSize = appConfig.windowSize
        
        if appConfig.rememberPositionPerDisplay {
            // Try to restore position for current display
            if let displayID = EdgeSnapper.shared.getCurrentDisplayID(for: window),
               let savedFrame = appConfig.getWindowFrame(for: displayID) {
                window.setFrame(savedFrame, display: true)
            } else {
                // Use optimal position
                let position = EdgeSnapper.shared.getOptimalWindowPosition(for: windowSize)
                let frame = CGRect(origin: position, size: windowSize)
                window.setFrame(frame, display: true)
            }
        } else if let global = appConfig.globalWindowFrame?.cgRect {
            window.setFrame(global, display: true)
        } else {
            let position = EdgeSnapper.shared.getOptimalWindowPosition(for: windowSize)
            let frame = CGRect(origin: position, size: windowSize)
            window.setFrame(frame, display: true)
        }
    }
    
    private func setupWindowObservers(_ window: NSWindow, appConfig: AppConfig) {
        // Add drag end observer for edge snapping
        NotificationCenter.default.addObserver(
            forName: NSWindow.didEndLiveResizeNotification,
            object: window,
            queue: .main
        ) { _ in
            EdgeSnapper.shared.snapWindowToEdge(window)
        }
        
        // Add move end observer
        NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification,
            object: window,
            queue: .main
        ) { _ in
            // Save position after a delay to avoid too frequent saves during dragging
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                if appConfig.rememberPositionPerDisplay {
                    if let displayID = EdgeSnapper.shared.getCurrentDisplayID(for: window) {
                        appConfig.setWindowFrame(window.frame, for: displayID)
                    }
                } else {
                    appConfig.globalWindowFrame = DisplayFrame(from: window.frame)
                    Persistence.shared.saveConfigThrottled()
                }
            }
        }
        
        // Add resize observer
        NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification,
            object: window,
            queue: .main
        ) { _ in
            if appConfig.rememberPositionPerDisplay {
                if let displayID = EdgeSnapper.shared.getCurrentDisplayID(for: window) {
                    appConfig.setWindowFrame(window.frame, for: displayID)
                }
            } else {
                appConfig.globalWindowFrame = DisplayFrame(from: window.frame)
                Persistence.shared.saveConfigThrottled()
            }
            appConfig.setCustomWindowSize(window.frame.size)
            
            // Also keep AppWindowProvider in sync when resize happens
            if window.identifier?.rawValue == "main" {
                AppWindowProvider.mainWindow = window
            }
        }
    }
    
    // Local safety helper so we don't depend on file inclusion
    private func ensureOnScreen(_ window: NSWindow) {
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
}

// Window access helper
struct WindowAccessor: NSViewRepresentable {
    let onWindowAvailable: (NSWindow) -> Void
    
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                self.onWindowAvailable(window)
            }
        }
        return view
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {}
}