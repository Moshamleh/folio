import SwiftUI
import AppKit

struct LicenseView: View {
    @StateObject private var licenseManager = LicenseManager.shared
    @State private var showActivationSheet = false
    @State private var licenseKey = ""
    @State private var isActivating = false
    @State private var activationError: String?
    @State private var clipboardChangeCount: Int = NSPasteboard.general.changeCount
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Status Section
            VStack(alignment: .leading, spacing: 8) {
                Text("License Status")
                    .font(.headline)
                
                HStack {
                    statusIcon
                    Text(licenseManager.status.displayText)
                        .font(.body)
                        .foregroundColor(statusColor)
                    
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(statusBackgroundColor, in: RoundedRectangle(cornerRadius: 8))
            }
            
            // Trial/Free messaging
            if case .trial(let daysLeft) = licenseManager.status {
                trialMessage(daysLeft: daysLeft)
            } else if case .free = licenseManager.status {
                freeMessage
            }
            
            // Action buttons
            HStack(spacing: 12) {
                if case .free = licenseManager.status {
                    Button("Buy Pro") {
                        openCheckout()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!BuildConfig.enableLicensing)
                    .help(BuildConfig.enableLicensing ? "Open checkout" : "Purchases not enabled in this build")
                }
                
                if case .trial(let daysLeft) = licenseManager.status, daysLeft <= 3 {
                    Button("Buy Pro") {
                        openCheckout()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!BuildConfig.enableLicensing)
                    .help(BuildConfig.enableLicensing ? "Open checkout" : "Purchases not enabled in this build")
                }
                
                Button("Activate License…") {
                    showActivationSheet = true
                }
                .buttonStyle(.bordered)
                .disabled(!BuildConfig.enableLicensing)
                .help(BuildConfig.enableLicensing ? "Activate license" : "Purchases not enabled in this build")
                
                if case .pro = licenseManager.status {
                    Button("Restore License") {
                        restoreLicense()
                    }
                    .buttonStyle(.bordered)
                }
            }
            
            if !BuildConfig.enableLicensing {
                Text("Purchases not enabled in this build.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
        }
        .padding(20)
        .sheet(isPresented: $showActivationSheet) {
            activationSheet
        }
    }
    
    private var statusIcon: some View {
        SwiftUI.Group {
            switch licenseManager.status {
            case .trial:
                Image(systemName: "clock.fill")
                    .foregroundColor(.orange)
            case .pro:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
            case .free:
                Image(systemName: "lock.fill")
                    .foregroundColor(.secondary)
            }
        }
        .font(.title3)
    }
    
    private var statusColor: Color {
        switch licenseManager.status {
        case .trial:
            return .orange
        case .pro:
            return .green
        case .free:
            return .secondary
        }
    }
    
    private var statusBackgroundColor: Color {
        switch licenseManager.status {
        case .trial:
            return .orange.opacity(0.1)
        case .pro:
            return .green.opacity(0.1)
        case .free:
            return .secondary.opacity(0.1)
        }
    }
    
    private func trialMessage(daysLeft: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Trial Active")
                .font(.headline)
                .foregroundColor(.orange)
            
            Text("You have \(daysLeft) day\(daysLeft == 1 ? "" : "s") left to try all Pro features. After the trial ends, you'll be switched to the Free version.")
                .font(.body)
                .foregroundColor(.secondary)
            
            if daysLeft <= 3 {
                Text("Don't lose access to your Pro features!")
                    .font(.body)
                    .fontWeight(.medium)
                    .foregroundColor(.orange)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.orange.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
    }
    
    private var freeMessage: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Unlock Pro Features")
                .font(.headline)
            
            VStack(alignment: .leading, spacing: 6) {
                proFeatureRow("Up to 4 groups for better organization", systemImage: "folder.badge.plus")
                proFeatureRow("Beautiful Glass theme", systemImage: "sparkles")
                proFeatureRow("Launch at Login for instant access", systemImage: "power")
            }
            
            Text("Upgrade to Pro to unlock these features and support continued development.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.blue.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
    }
    
    private func proFeatureRow(_ text: String, systemImage: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .foregroundColor(.blue)
                .frame(width: 16)
            
            Text(text)
                .font(.body)
        }
    }
    
    private var activationSheet: some View {
        VStack(spacing: 20) {
            // Header
            VStack(spacing: 8) {
                Image(systemName: "key.fill")
                    .font(.system(size: 32))
                    .foregroundColor(.accentColor)
                
                Text("Activate License")
                    .font(.title2)
                    .fontWeight(.semibold)
                
                Text("Enter your license key to unlock Pro features")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            // License key input
            VStack(alignment: .leading, spacing: 8) {
                Text("License Key")
                    .font(.headline)
                
                TextField("Enter your license key", text: $licenseKey)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .onReceive(Timer.publish(every: 0.8, on: .main, in: .common).autoconnect()) { _ in
                        let newCount = NSPasteboard.general.changeCount
                        if newCount != clipboardChangeCount {
                            clipboardChangeCount = newCount
                            if let clipboardString = NSPasteboard.general.string(forType: .string),
                               clipboardString.contains("QUICKFOLDER") || clipboardString.contains("QF-") {
                                licenseKey = clipboardString.trimmingCharacters(in: .whitespacesAndNewlines)
                            }
                        }
                    }
                
                if let error = activationError {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                }
            }
            
            // Buttons
            HStack(spacing: 12) {
                Button("Cancel") {
                    showActivationSheet = false
                    licenseKey = ""
                    activationError = nil
                }
                .buttonStyle(.bordered)
                
                Button("Activate") {
                    activateLicense()
                }
                .buttonStyle(.borderedProminent)
                .disabled(licenseKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isActivating)
            }
            
            if isActivating {
                ProgressView("Validating license...")
                    .progressViewStyle(CircularProgressViewStyle())
            }
        }
        .padding(32)
        .frame(width: 400)
        .background(.regularMaterial)
    }
    
    private func activateLicense() {
        guard BuildConfig.enableLicensing else {
            AppLog.info("Licensing disabled (BuildConfig) — skipping activation")
            activationError = "Purchases not enabled in this build."
            return
        }
        isActivating = true
        activationError = nil
        
        licenseManager.activate(licenseKey: licenseKey) { result in
            DispatchQueue.main.async {
                isActivating = false
                
                switch result {
                case .success:
                    showActivationSheet = false
                    licenseKey = ""
                    activationError = nil
                case .failure(let error):
                    activationError = error.localizedDescription
                }
            }
        }
    }
    
    private func restoreLicense() {
        // In a real implementation, this would re-validate the current license
        licenseManager.updateStatus()
    }

    private func openCheckout() {
        // Provide a sane default checkout URL; replace with real product link.
        guard BuildConfig.enableLicensing else {
            AppLog.info("Licensing disabled (BuildConfig) — skipping checkout open")
            return
        }
        // Use BuildConfig.checkoutURL if provided (placeholder allowed); if invalid, no-op
        guard let url = BuildConfig.checkoutURL, LemonSqueezyService.isValidVerifyURL(url) else {
            AppLog.info("Checkout URL not configured or invalid; skipping")
            return
        }
        _ = LemonSqueezyService().openCheckout(url: url)
    }
}