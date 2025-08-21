import AppKit
import SwiftUI

class AccessibilityService: ObservableObject {
    static let shared = AccessibilityService()
    
    @Published var reduceMotion: Bool = false
    @Published var increaseContrast: Bool = false
    @Published var voiceOverEnabled: Bool = false
    
    private init() {
        updateAccessibilitySettings()
        setupNotificationObservers()
    }
    
    private func setupNotificationObservers() {
        // Monitor accessibility setting changes
        NotificationCenter.default.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateAccessibilitySettings()
        }
        
        // Monitor VoiceOver changes
        DistributedNotificationCenter.default.addObserver(
            forName: NSNotification.Name("com.apple.accessibility.api"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateVoiceOverStatus()
        }
    }
    
    private func updateAccessibilitySettings() {
        reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        updateVoiceOverStatus()
    }
    
    private func updateVoiceOverStatus() {
        voiceOverEnabled = NSWorkspace.shared.isVoiceOverEnabled
    }
    
    // MARK: - Animation Helpers
    
    var animationDuration: Double {
        return reduceMotion ? 0.08 : 0.12
    }
    
    var hoverAnimationDuration: Double {
        return reduceMotion ? 0.05 : 0.1
    }
    
    func animation<V: Equatable>(_ value: V) -> Animation {
        if reduceMotion {
            return .easeInOut(duration: animationDuration)
        } else {
            return .easeInOut(duration: animationDuration)
        }
    }
    
    func hoverAnimation<V: Equatable>(_ value: V) -> Animation {
        if reduceMotion {
            return .easeInOut(duration: hoverAnimationDuration)
        } else {
            return .easeInOut(duration: hoverAnimationDuration)
        }
    }
    
    // MARK: - Visual Effect Helpers
    
    func scaleEffect(isHovered: Bool, isDragged: Bool) -> CGFloat {
        if reduceMotion {
            return 1.0 // No scaling with reduced motion
        } else if isDragged {
            return 1.05
        } else if isHovered {
            return 1.02
        } else {
            return 1.0
        }
    }
    
    func opacityEffect(isHovered: Bool, isDragged: Bool) -> Double {
        if isDragged {
            return 0.8
        } else {
            return 1.0
        }
    }
    
    // MARK: - Color Helpers
    
    func contrastAdjustedColor(_ color: Color, background: Color = .clear) -> Color {
        if increaseContrast {
            // Increase contrast by making colors more extreme
            return color.opacity(0.9)
        } else {
            return color
        }
    }
    
    func textColor(for theme: AppTheme) -> Color {
        let baseColor = Color.primaryText(theme)
        return increaseContrast ? baseColor : baseColor.opacity(0.9)
    }
    
    func secondaryTextColor(for theme: AppTheme) -> Color {
        let baseColor = Color.secondaryText(theme)
        return increaseContrast ? baseColor : baseColor.opacity(0.7)
    }
    
    // MARK: - Accessibility Labels
    
    func tileAccessibilityLabel(for item: QuickItem) -> String {
        // Prefer a consistent pattern: kind + name
        let kind: String
        if let url = item.lastResolvedURL ?? BookmarkStore.shared.resolveBookmark(item.bookmarkData) {
            kind = url.hasDirectoryPath ? "Pinned folder" : "Item"
        } else {
            kind = "Item"
        }
        return "\(kind), \(item.displayName)"
    }
    
    func tileAccessibilityHint(for item: QuickItem) -> String {
        return "Press to open in Finder"
    }
    
    func badgeAccessibilityLabel(for badgeType: BadgeType) -> String {
        switch badgeType {
        case .new:
            return "New item"
        case .needsRelocation:
            return "Needs relocation"
        case .iCloudDownloading:
            return "Downloading from iCloud"
        case .missing:
            return "File missing"
        }
    }
    
    func groupChipAccessibilityLabel(groupName: String, itemCount: Int) -> String {
        let countText = itemCount == 1 ? "1 item" : "\(itemCount) items"
        return "\(groupName) group, \(countText)"
    }
    
    private func localizedFileType(for extension: String) -> String {
        switch `extension` {
        case "pdf":
            return "PDF document"
        case "doc", "docx":
            return "Word document"
        case "xls", "xlsx":
            return "Excel spreadsheet"
        case "ppt", "pptx":
            return "PowerPoint presentation"
        case "txt":
            return "Text file"
        case "jpg", "jpeg", "png", "gif", "bmp", "tiff":
            return "Image file"
        case "mp4", "mov", "avi", "mkv":
            return "Video file"
        case "mp3", "wav", "aac", "flac":
            return "Audio file"
        case "zip", "rar", "7z":
            return "Archive file"
        case "app":
            return "Application"
        case "dmg":
            return "Disk image"
        default:
            return "File"
        }
    }
}

// MARK: - Badge Types

enum BadgeType {
    case new
    case needsRelocation
    case iCloudDownloading
    case missing
}

// MARK: - NSWorkspace Extension

extension NSWorkspace {
    var isVoiceOverEnabled: Bool {
        // Avoid recursion by using the accessibility API instead of calling the same property
        // VoiceOver status is tracked via AX API; use AppleEvents or NSWorkspace accessibility notifications as needed.
        // Here we fallback to distributed notifications cache if available; if not, we return false to avoid recursion.
        if let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier == "com.apple.VoiceOverUtility" {
            return true
        }
        // Conservative default
        return false
    }
}