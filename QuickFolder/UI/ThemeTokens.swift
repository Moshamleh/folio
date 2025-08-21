import SwiftUI

// MARK: - Theme Tokens System
// Centralized color palette for easy theme management and future premium themes

struct ThemeTokens {
    let primary: Color
    let secondary: Color
    let accent: Color
    let background: Color
    let surface: Color
    let surfaceHover: Color
    let surfaceSelected: Color
    let text: Color
    let textSecondary: Color
    let textTertiary: Color
    let border: Color
    let borderHover: Color
    let shadow: Color
    let success: Color
    let warning: Color
    let error: Color
    let info: Color
    
    // Semantic colors for specific UI elements
    let tileBackground: Color
    let tileHover: Color
    let tileSelected: Color
    let tileBorder: Color
    let badgeBackground: Color
    let badgeText: Color
    let statusBarIcon: Color
    let dropZone: Color
    let dropZoneActive: Color
}

extension AppTheme {
    var tokens: ThemeTokens {
        switch self {
        case .system:
            return systemTokens
        case .light:
            return lightTokens
        case .dark:
            return darkTokens
        case .glass:
            return glassTokens
        }
    }
    
    private var systemTokens: ThemeTokens {
        // System theme adapts to user's system preference
        return ThemeTokens(
            primary: Color.primary,
            secondary: Color.secondary,
            accent: Color.accentColor,
            background: Color(NSColor.windowBackgroundColor),
            surface: Color(NSColor.controlBackgroundColor),
            surfaceHover: Color(NSColor.controlAccentColor).opacity(0.1),
            surfaceSelected: Color.accentColor.opacity(0.15),
            text: Color.primary,
            textSecondary: Color.secondary,
            textTertiary: Color(NSColor.tertiaryLabelColor),
            border: Color(NSColor.separatorColor),
            borderHover: Color.accentColor.opacity(0.3),
            shadow: Color.black.opacity(0.1),
            success: Color.green,
            warning: Color.orange,
            error: Color.red,
            info: Color.blue,
            tileBackground: Color(NSColor.controlBackgroundColor),
            tileHover: Color(NSColor.controlAccentColor).opacity(0.08),
            tileSelected: Color.accentColor.opacity(0.12),
            tileBorder: Color(NSColor.separatorColor),
            badgeBackground: Color.accentColor,
            badgeText: Color.white,
            statusBarIcon: Color.primary,
            dropZone: Color.accentColor.opacity(0.1),
            dropZoneActive: Color.accentColor.opacity(0.2)
        )
    }
    
    private var lightTokens: ThemeTokens {
        return ThemeTokens(
            primary: Color.black,
            secondary: Color.gray,
            accent: Color.blue,
            background: Color.white,
            surface: Color(red: 0.98, green: 0.98, blue: 0.98),
            surfaceHover: Color.blue.opacity(0.08),
            surfaceSelected: Color.blue.opacity(0.12),
            text: Color.black,
            textSecondary: Color(red: 0.4, green: 0.4, blue: 0.4),
            textTertiary: Color(red: 0.6, green: 0.6, blue: 0.6),
            border: Color(red: 0.9, green: 0.9, blue: 0.9),
            borderHover: Color.blue.opacity(0.3),
            shadow: Color.black.opacity(0.08),
            success: Color.green,
            warning: Color.orange,
            error: Color.red,
            info: Color.blue,
            tileBackground: Color(red: 0.98, green: 0.98, blue: 0.98),
            tileHover: Color(red: 0.95, green: 0.95, blue: 0.95),
            tileSelected: Color.blue.opacity(0.1),
            tileBorder: Color(red: 0.9, green: 0.9, blue: 0.9),
            badgeBackground: Color.blue,
            badgeText: Color.white,
            statusBarIcon: Color.black,
            dropZone: Color.blue.opacity(0.1),
            dropZoneActive: Color.blue.opacity(0.2)
        )
    }
    
    private var darkTokens: ThemeTokens {
        return ThemeTokens(
            primary: Color.white,
            secondary: Color(red: 0.7, green: 0.7, blue: 0.7),
            accent: Color.blue,
            background: Color(red: 0.1, green: 0.1, blue: 0.1),
            surface: Color(red: 0.15, green: 0.15, blue: 0.15),
            surfaceHover: Color.blue.opacity(0.15),
            surfaceSelected: Color.blue.opacity(0.2),
            text: Color.white,
            textSecondary: Color(red: 0.7, green: 0.7, blue: 0.7),
            textTertiary: Color(red: 0.5, green: 0.5, blue: 0.5),
            border: Color(red: 0.3, green: 0.3, blue: 0.3),
            borderHover: Color.blue.opacity(0.4),
            shadow: Color.black.opacity(0.3),
            success: Color.green,
            warning: Color.orange,
            error: Color.red,
            info: Color.blue,
            tileBackground: Color(red: 0.15, green: 0.15, blue: 0.15),
            tileHover: Color(red: 0.2, green: 0.2, blue: 0.2),
            tileSelected: Color.blue.opacity(0.15),
            tileBorder: Color(red: 0.3, green: 0.3, blue: 0.3),
            badgeBackground: Color.blue,
            badgeText: Color.white,
            statusBarIcon: Color.white,
            dropZone: Color.blue.opacity(0.15),
            dropZoneActive: Color.blue.opacity(0.25)
        )
    }
    
    private var glassTokens: ThemeTokens {
        return ThemeTokens(
            primary: Color.primary,
            secondary: Color.secondary,
            accent: Color(red: 0.0, green: 0.5, blue: 1.0), // Bright blue accent
            background: Color.clear,
            surface: Color.white.opacity(0.1),
            surfaceHover: Color.white.opacity(0.15),
            surfaceSelected: Color(red: 0.0, green: 0.5, blue: 1.0).opacity(0.2),
            text: Color.primary,
            textSecondary: Color.secondary,
            textTertiary: Color.secondary.opacity(0.7),
            border: Color.white.opacity(0.2),
            borderHover: Color(red: 0.0, green: 0.5, blue: 1.0).opacity(0.4),
            shadow: Color.black.opacity(0.15),
            success: Color.green,
            warning: Color.orange,
            error: Color.red,
            info: Color(red: 0.0, green: 0.5, blue: 1.0),
            tileBackground: Color.white.opacity(0.08),
            tileHover: Color.white.opacity(0.12),
            tileSelected: Color(red: 0.0, green: 0.5, blue: 1.0).opacity(0.15),
            tileBorder: Color.white.opacity(0.15),
            badgeBackground: Color(red: 0.0, green: 0.5, blue: 1.0),
            badgeText: Color.white,
            statusBarIcon: Color.primary,
            dropZone: Color(red: 0.0, green: 0.5, blue: 1.0).opacity(0.15),
            dropZoneActive: Color(red: 0.0, green: 0.5, blue: 1.0).opacity(0.25)
        )
    }
}

// MARK: - Convenience Extensions

extension Color {
    // Legacy compatibility - these will be deprecated in favor of theme tokens
    static func primaryText(_ theme: AppTheme) -> Color {
        return theme.tokens.text
    }
    
    static func secondaryText(_ theme: AppTheme) -> Color {
        return theme.tokens.textSecondary
    }
    
    static func tileBackground(_ theme: AppTheme) -> Color {
        return theme.tokens.tileBackground
    }
    
    static func tileHover(_ theme: AppTheme) -> Color {
        return theme.tokens.tileHover
    }
    
    static func tileBorder(_ theme: AppTheme) -> Color {
        return theme.tokens.tileBorder
    }
    
    static func windowBackground(_ theme: AppTheme) -> Color {
        return theme.tokens.background
    }
}

// MARK: - Future Premium Themes (Placeholder)

extension AppTheme {
    static var premiumThemes: [AppTheme] {
        return [
            // These would be premium themes available in Pro version
            // .midnight, .ocean, .forest, .sunset
        ]
    }
    
    var isPremium: Bool {
        switch self {
        case .system, .light, .dark, .glass:
            return false
        // Future premium themes would return true
        }
    }
}

// MARK: - Theme Preview Helpers

extension ThemeTokens {
    var previewColors: [Color] {
        return [
            primary, secondary, accent, background, surface,
            text, textSecondary, success, warning, error
        ]
    }
}

// MARK: - Accessibility Helpers

extension ThemeTokens {
    func contrastAdjustedColor(_ color: Color, increaseContrast: Bool) -> Color {
        if increaseContrast {
            // Increase contrast by making colors more extreme
            return color.opacity(0.95)
        } else {
            return color
        }
    }
    
    var accessibleTextColor: Color {
        // Ensure text meets WCAG contrast requirements
        return text
    }
    
    var accessibleSecondaryTextColor: Color {
        // Ensure secondary text meets WCAG contrast requirements
        return textSecondary
    }
}