import Foundation
import AppKit

class EdgeSnapper: ObservableObject {
    static let shared = EdgeSnapper()
    
    private let snapThreshold: CGFloat = 24.0
    private let edgeInset: CGFloat = 12.0
    
    private init() {}
    
    func snapWindowToEdge(_ window: NSWindow) {
        guard let screen = window.screen ?? NSScreen.main else { return }
        
        let screenFrame = screen.visibleFrame
        let windowFrame = window.frame
        let windowCenter = CGPoint(
            x: windowFrame.midX,
            y: windowFrame.midY
        )
        
        var newOrigin = windowFrame.origin
        var snapped = false
        
        // Calculate distances to each edge
        let leftDistance = windowCenter.x - screenFrame.minX
        let rightDistance = screenFrame.maxX - windowCenter.x
        let topDistance = screenFrame.maxY - windowCenter.y
        let bottomDistance = windowCenter.y - screenFrame.minY
        
        // Find the closest edge
        let minDistance = min(leftDistance, rightDistance, topDistance, bottomDistance)
        
        // Only snap if within threshold
        if minDistance <= snapThreshold {
            if minDistance == leftDistance {
                // Snap to left edge
                newOrigin.x = screenFrame.minX + edgeInset
                snapped = true
            } else if minDistance == rightDistance {
                // Snap to right edge
                newOrigin.x = screenFrame.maxX - windowFrame.width - edgeInset
                snapped = true
            } else if minDistance == topDistance {
                // Snap to top edge
                newOrigin.y = screenFrame.maxY - windowFrame.height - edgeInset
                snapped = true
            } else if minDistance == bottomDistance {
                // Snap to bottom edge
                newOrigin.y = screenFrame.minY + edgeInset
                snapped = true
            }
        }
        
        if snapped {
            // Ensure the window stays within screen bounds
            newOrigin.x = max(screenFrame.minX + edgeInset, 
                             min(newOrigin.x, screenFrame.maxX - windowFrame.width - edgeInset))
            newOrigin.y = max(screenFrame.minY + edgeInset, 
                             min(newOrigin.y, screenFrame.maxY - windowFrame.height - edgeInset))
            
            let newFrame = CGRect(origin: newOrigin, size: windowFrame.size)
            window.setFrame(newFrame, display: true, animate: true)
            
            // Save the new position
            if let displayID = getCurrentDisplayID(for: window) {
                AppConfig.shared.setWindowFrame(newFrame, for: displayID)
            }
        }
    }
    
    func getCurrentDisplayID(for window: NSWindow) -> String? {
        guard let screen = window.screen else { return nil }
        
        // Prefer NSScreen.localizedName (macOS 12+). If unavailable, synthesize a stable key from frame.
        if #available(macOS 12.0, *) {
            let name = screen.localizedName
            if !name.isEmpty { return name }
        }
        // Fallback: stable key based on visibleFrame
        let f = screen.visibleFrame
        return String(format: "screen_%.0f_%.0f_%.0f_%.0f", f.origin.x, f.origin.y, f.size.width, f.size.height)
    }
    
    func getOptimalWindowPosition(for size: CGSize, on screen: NSScreen? = nil) -> CGPoint {
        let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first!
        let screenFrame = targetScreen.visibleFrame
        
        // Default to center of screen
        let centerX = screenFrame.midX - size.width / 2
        let centerY = screenFrame.midY - size.height / 2
        
        return CGPoint(x: centerX, y: centerY)
    }
}