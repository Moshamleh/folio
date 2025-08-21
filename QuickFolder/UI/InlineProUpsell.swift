import SwiftUI

enum UpsellArea { case sync }

struct InlineProUpsell: View {
    let area: UpsellArea
    @State private var show = false
    @State private var showingFromEvent = false
    
    var body: some View {
        Group {
            if show && !LicenseManager.shared.isProEffective {
                HStack(spacing: 10) {
                    Image(systemName: "crown.fill").foregroundColor(.yellow)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sync across Macs")
                            .font(.subheadline.weight(.semibold))
                        Text("Unlock cloud sync, themes, and more with a free trial. No modal popups.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Start Trial") {
                        CrashReportingService.shared.reportEvent("trial_start_clicked", metadata: ["source": "inline_upsell_sync"])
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
            showingFromEvent = true
        }
        .onAppear {
            // Show by default when viewing Sync tab (gentle) for Free users
            if !LicenseManager.shared.isProEffective { show = true }
        }
    }
}