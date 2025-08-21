import SwiftUI
import AppKit

struct ThemeEnvironment {
    let theme: AppTheme
    let colorScheme: ColorScheme
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    
    init(theme: AppTheme) {
        self.theme = theme
        
        switch theme {
        case .light:
            self.colorScheme = .light
            self.material = .windowBackground
            self.blendingMode = .behindWindow
        case .dark:
            self.colorScheme = .dark
            self.material = .windowBackground
            self.blendingMode = .behindWindow
        case .glass:
            self.colorScheme = .dark
            self.material = .hudWindow
            self.blendingMode = .behindWindow
        }
    }
}

struct ThemeModifier: ViewModifier {
    let theme: AppTheme
    @State private var themeEnvironment: ThemeEnvironment
    
    init(theme: AppTheme) {
        self.theme = theme
        self._themeEnvironment = State(initialValue: ThemeEnvironment(theme: theme))
    }
    
    func body(content: Content) -> some View {
        content
            .preferredColorScheme(themeEnvironment.colorScheme)
            .background(
                VisualEffectView(
                    material: themeEnvironment.material,
                    blendingMode: themeEnvironment.blendingMode
                )
            )
            .onChange(of: theme) { newTheme in
                withAnimation(.easeInOut(duration: 0.12)) {
                    themeEnvironment = ThemeEnvironment(theme: newTheme)
                }
            }
    }
}

struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }
    
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

extension View {
    func themedBackground(_ theme: AppTheme) -> some View {
        modifier(ThemeModifier(theme: theme))
    }
}

// Theme-aware colors
extension Color {
    static func themed(_ theme: AppTheme, light: Color, dark: Color, glass: Color? = nil) -> Color {
        switch theme {
        case .light:
            return light
        case .dark:
            return dark
        case .glass:
            return glass ?? dark
        }
    }
    
    static func primaryText(_ theme: AppTheme) -> Color {
        themed(theme, light: .black, dark: .white, glass: .white)
    }
    
    static func secondaryText(_ theme: AppTheme) -> Color {
        themed(theme, light: .gray, dark: .gray, glass: Color.white.opacity(0.7))
    }
    
    static func tileBackground(_ theme: AppTheme) -> Color {
        themed(theme, 
               light: Color.black.opacity(0.05), 
               dark: Color.white.opacity(0.1),
               glass: Color.white.opacity(0.15))
    }
    
    static func tileHover(_ theme: AppTheme) -> Color {
        themed(theme, 
               light: Color.black.opacity(0.1), 
               dark: Color.white.opacity(0.15),
               glass: Color.white.opacity(0.25))
    }
}