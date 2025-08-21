import AppKit

// Subtle, non-blocking haptics and optional click sound
enum Haptics {
    static func tick() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
    static func confirm() {
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
    }
    static func tapSound() {
        // Very light, non-blocking system sound; keep optional at callsites
        NSSound(named: NSSound.Name("Pop"))?.play()
    }
}