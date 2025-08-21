import SwiftUI

struct SyncLiteStatusView: View {
    @ObservedObject private var sync = SyncLite.shared

    private func statusText() -> (label: String, color: Color) {
        if !sync.isOn { return ("Off", .secondary) }
        if FileManager.default.ubiquityIdentityToken == nil { return ("Offline", .orange) }
        if FeatureFlags.syncPushEnabled == false { return ("Limited", .yellow) } // polling only
        return ("Connected", .green)
    }

    var body: some View {
        let st = statusText()
        HStack(spacing: 8) {
            Circle().fill(st.color).frame(width: 8, height: 8)
            Text(st.label)
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text("Last pull: \(relative(sync.lastPullAt))")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Text("Last push: \(relative(sync.lastPushAt))")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
    }

    private func relative(_ date: Date?) -> String {
        guard let d = date else { return "never" }
        return RelativeDateTimeFormatter().localizedString(for: d, relativeTo: Date())
    }
}