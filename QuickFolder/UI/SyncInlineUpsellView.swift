import SwiftUI

struct SyncInlineUpsellView: View {
    @State private var show = false
    var body: some View {
        Group {
            if show && !LicenseManager.shared.isProEffective {
                HStack(spacing: 10) {
                    Image(systemName: "crown.fill").foregroundColor(.yellow)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sync across Macs")
                            .font(.subheadline.weight(.semibold))
                        Text("Unlock cloud sync, themes, and more with a free trial.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Start Trial") {
                        LicenseManager.shared.startTrial { _ in }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(10)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("QF_ShowInlineProUpsell_Sync"))) { _ in
            show = true
        }
        .onAppear {
            if !LicenseManager.shared.isProEffective { show = true }
        }
    }
}