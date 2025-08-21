import SwiftUI
import AppKit

struct FirstRunChecklistBanner: View {
    @EnvironmentObject var appConfig: AppConfig
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulseA = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                Label("Get started", systemImage: "sparkles")
                    .font(.headline)
                Spacer()
                Button("Dismiss") {
                    appConfig.firstRunChecklistDismissed = true
                    appConfig.saveConfiguration()
                }
                .buttonStyle(.bordered)
            }
            
            HStack(spacing: 10) {
                // 1) Live Downloads (already on)
                FirstRunCard(
                    title: "Live Downloads",
                    subtitle: "Already on",
                    icon: "arrow.down.circle",
                    highlight: !reduceMotion,
                    action: {
                        // One-time pulse highlight of downloads button
                        appConfig.didFirstRunLiveDownloads = true
                        appConfig.saveConfiguration()
                        // Post a small toast for confirmation
                        InfoHUDCenter.info("Downloads chip is live in the toolbar")
                    }
                )
                
                // 2) Press ⌘K to open anything
                FirstRunCard(
                    title: "Press ⌘K to open anything",
                    subtitle: "Try it",
                    icon: "command",
                    highlight: false,
                    action: {
                        // Simulate a Cmd+K open once, without affecting metrics
                        appConfig.didFirstRunCmdK = true
                        appConfig.saveConfiguration()
                        // Present palette directly without perf harness
                        CommandPaletteController.shared.present()
                    }
                )
                
                // 3) Bind ⌥1…⌥9 to folders
                FirstRunCard(
                    title: "Bind ⌥1…⌥9 to folders",
                    subtitle: "Open Shortcuts",
                    icon: "keyboard",
                    highlight: false,
                    action: {
                        appConfig.didFirstRunHotkeys = true
                        appConfig.saveConfiguration()
                        // Deep-link to Preferences Shortcuts pane
                        NotificationCenter.default.post(name: .showPreferences, object: nil)
                        NotificationCenter.default.post(name: Notification.Name("QF_PreferencesShowShortcuts"), object: nil)
                    }
                )
            }
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
}

private struct FirstRunCard: View {
    let title: String
    let subtitle: String
    let icon: String
    var highlight: Bool
    var action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false
    
    var body: some View {
        Button(action: {
            action()
        }) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: icon)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold))
                    Text(subtitle).font(.caption).foregroundColor(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(width: 220, height: 56)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.white.opacity(0.05))
                    if highlight && !reduceMotion {
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.accentColor.opacity(pulse ? 0.9 : 0.2), lineWidth: 2)
                            .animation(.easeInOut(duration: 0.6).repeatCount(2, autoreverses: true), value: pulse)
                            .onAppear { pulse = true }
                    } else if highlight && reduceMotion {
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.accentColor.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [4]))
                    }
                }
            )
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text(subtitle))
    }
}