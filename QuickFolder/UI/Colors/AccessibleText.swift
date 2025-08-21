import SwiftUI
import AppKit

enum AccessibleText {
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

extension Color {
    /// Bridge to NSColor for the utility above
    var nsColor: NSColor {
        #if canImport(AppKit)
        return NSColor(self)
        #else
        return NSColor.labelColor
        #endif
    }
}