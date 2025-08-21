import SwiftUI
import AppKit

struct UpgradeModalView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var licenseKey: String = ""
    @State private var isVerifying = false
    @State private var error: String?
    
    // Analytics context for impressions
    var source: String = "unknown"
    
    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Text("QuickFolder Pro — Focus, Don’t File").font(.title2).bold()
                Text("$3/month or $29/year billed annually (save 20%)").font(.headline)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Keep your workspace consistent across Macs. Color folders, automate sorting, and get priority updates. No telemetry, no ads — your files never leave your Mac without your say‑so.")
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(.secondary)
                        .font(.callout)
                    HStack(spacing: 16) {
                        Label("7‑day free trial. Cancel anytime.", systemImage: "checkmark.seal")
                        Label("Payments securely handled by Lemon Squeezy.", systemImage: "lock.shield")
                    }
                    .foregroundStyle(.secondary)
                    .font(.footnote)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            
            HStack(spacing: 12) {
                Button("Upgrade Now") {
                    CrashReportingService.shared.reportEvent("upgrade_clicked", metadata: ["source": "upgrade_modal"])
                    openCheckout()
                }
                .buttonStyle(.borderedProminent)
                Button("Enter License Key…") { /* focus field below */ }
                if !LicenseManager.shared.isProEffective {
                    Button("Start Free Trial (7 days)") {
                        CrashReportingService.shared.reportEvent("trial_start_clicked", metadata: ["source": "upgrade_modal"])
                        LicenseManager.shared.startTrial { result in
                            DispatchQueue.main.async { if case .success = result { dismiss() } }
                        }
                    }
                    .disabled(!(BuildConfig.enableLicensing && BuildConfig.licenseVerificationEnabled) || (LicenseManager.shared.trialEndsAt != nil))
                }
                Spacer()
            }
            Text("After purchase you’ll receive a license key via email.")
                .font(.footnote)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            if let end = LicenseManager.shared.trialEndsAt, Date() < end {
                let daysLeft = max(1, Int(ceil(end.timeIntervalSinceNow / (24*60*60))))
                Text("\(daysLeft) day\(daysLeft == 1 ? "" : "s") left in trial")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            
            HStack {
                TextField("Enter license key (e.g. QF-XXXX-XXXX)", text: $licenseKey)
                    .textFieldStyle(.roundedBorder)
                    .disabled(isVerifying)
                Button(isVerifying ? "Verifying…" : "Activate") {
                    guard !licenseKey.isEmpty else { return }
                    isVerifying = true
                    LicenseManager.shared.activate(licenseKey: licenseKey) { result in
                        DispatchQueue.main.async {
                            isVerifying = false
                            switch result {
                            case .success:
                                dismiss()
                            case .failure(let err):
                                error = err.localizedDescription
                            }
                        }
                    }
                }
                .disabled(isVerifying)
            }
            if let error { Text(error).foregroundColor(.red).font(.footnote) }
            HStack {
                Text("You can keep using the Free version forever.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                Spacer()
                Button("Close") { dismiss() }
            }
        }
        .padding(20)
        .frame(minWidth: 460, idealWidth: 560, maxWidth: 640)
        .onAppear {
            CrashReportingService.shared.reportEvent("upgrade_modal_shown", metadata: ["source": source])
        }
    }
    
    @ViewBuilder private func bullet(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.seal").foregroundColor(.accentColor)
            Text(text)
        }
    }
    
    private func openCheckout() {
        // TODO: Replace with your real Lemon Squeezy checkout link
        let urlString = BuildConfig.checkoutURL?.absoluteString ?? "https://example.com/coming-soon"
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }
}