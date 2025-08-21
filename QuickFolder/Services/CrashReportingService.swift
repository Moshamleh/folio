import Foundation
import AppKit

// Simple crash reporting service (would integrate with Sentry or TelemetryDeck in production)
class CrashReportingService: ObservableObject {
    static let shared = CrashReportingService()
    
    @Published var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: "crashReportingEnabled")
            if isEnabled {
                enableCrashReporting()
            } else {
                disableCrashReporting()
            }
        }
    }
    
    private var hasShownConsentDialog = false
    
    private init() {
        // Default OFF for existing users, prompt for new users
        let hasLaunchedBefore = UserDefaults.standard.bool(forKey: "hasLaunchedBefore")
        
        if hasLaunchedBefore {
            // Existing user - default OFF
            isEnabled = UserDefaults.standard.bool(forKey: "crashReportingEnabled")
        } else {
            // New user - prompt for consent
            isEnabled = false
            UserDefaults.standard.set(true, forKey: "hasLaunchedBefore")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.showConsentDialog()
            }
        }
    }
    
    private func showConsentDialog() {
        guard !hasShownConsentDialog else { return }
        hasShownConsentDialog = true
        
        let alert = NSAlert()
        alert.messageText = "Help Improve Folio"
        alert.informativeText = """
        Would you like to help improve Folio by automatically sending crash reports?
        
        • No personal information is collected
        • Only technical crash data is sent
        • You can change this setting anytime in Preferences
        • This helps us fix bugs and improve stability
        """
        
        alert.addButton(withTitle: "Enable Crash Reporting")
        alert.addButton(withTitle: "No Thanks")
        
        alert.alertStyle = .informational
        
        let response = alert.runModal()
        
        if response == .alertFirstButtonReturn {
            isEnabled = true
        }
    }
    
    private func enableCrashReporting() {
        // In a real implementation, this would initialize Sentry or TelemetryDeck
        AppLog.info("Crash reporting enabled")
        
        // Set up exception handler
        NSSetUncaughtExceptionHandler { exception in
            CrashReportingService.shared.reportCrash(exception: exception)
        }
        
        // Set up signal handler for crashes
        signal(SIGABRT) { signal in
            CrashReportingService.shared.reportSignal(signal: signal)
        }
        signal(SIGILL) { signal in
            CrashReportingService.shared.reportSignal(signal: signal)
        }
        signal(SIGSEGV) { signal in
            CrashReportingService.shared.reportSignal(signal: signal)
        }
        signal(SIGFPE) { signal in
            CrashReportingService.shared.reportSignal(signal: signal)
        }
        signal(SIGBUS) { signal in
            CrashReportingService.shared.reportSignal(signal: signal)
        }
    }
    
    private func disableCrashReporting() {
        AppLog.info("Crash reporting disabled")
        
        // Remove exception handler
        NSSetUncaughtExceptionHandler(nil)
        
        // Reset signal handlers to default
        signal(SIGABRT, SIG_DFL)
        signal(SIGILL, SIG_DFL)
        signal(SIGSEGV, SIG_DFL)
        signal(SIGFPE, SIG_DFL)
        signal(SIGBUS, SIG_DFL)
    }
    
    private func reportCrash(exception: NSException) {
        guard isEnabled else { return }
        
        let crashReport = CrashReport(
            type: .exception,
            name: exception.name.rawValue,
            reason: exception.reason,
            callStack: exception.callStackSymbols,
            timestamp: Date()
        )
        
        sendCrashReport(crashReport)
    }
    
    private func reportSignal(signal: Int32) {
        guard isEnabled else { return }
        
        let crashReport = CrashReport(
            type: .signal,
            name: "Signal \(signal)",
            reason: signalDescription(for: signal),
            callStack: Thread.callStackSymbols,
            timestamp: Date()
        )
        
        sendCrashReport(crashReport)
    }
    
    private func sendCrashReport(_ report: CrashReport) {
        // In a real implementation, this would send to Sentry/TelemetryDeck
        AppLog.info("Crash report generated: \(report.name)")
        
        // For now, just log to console and save locally for debugging
        saveCrashReportLocally(report)
    }
    
    private func saveCrashReportLocally(_ report: CrashReport) {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(report)
            
            let crashesDirectory = getCrashesDirectory()
            let filename = "crash_\(Int(report.timestamp.timeIntervalSince1970)).json"
            let fileURL = crashesDirectory.appendingPathComponent(filename)
            
            try data.write(to: fileURL)
            AppLog.info("Crash report saved to: \(fileURL.path)")
        } catch {
            AppLog.error("Failed to save crash report: \(error.localizedDescription)")
        }
    }
    
    private func getCrashesDirectory() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let crashesDir = appSupport.appendingPathComponent("com.grm.quickfolder").appendingPathComponent("crashes")
        
        try? FileManager.default.createDirectory(at: crashesDir, withIntermediateDirectories: true)
        return crashesDir
    }
    
    private func signalDescription(for signal: Int32) -> String {
        switch signal {
        case SIGABRT:
            return "Process abort signal"
        case SIGILL:
            return "Illegal instruction"
        case SIGSEGV:
            return "Segmentation violation"
        case SIGFPE:
            return "Floating-point exception"
        case SIGBUS:
            return "Bus error"
        default:
            return "Unknown signal"
        }
    }
    
    // MARK: - Public API
    
    func reportError(_ error: Error, context: String? = nil) {
        guard isEnabled else { return }
        
        _ = ErrorReport(
            error: error,
            context: context,
            timestamp: Date()
        )
        
        // In production, send to crash reporting service
        AppLog.error("Error reported: \(error.localizedDescription)")
        if let context = context {
            AppLog.debug("Context: \(context)")
        }
    }
    
    func reportEvent(_ event: String, metadata: [String: Any]? = nil) {
        guard isEnabled else { return }
        
        // In production, send to analytics service
        AppLog.info("Event: \(event)")
        if let metadata = metadata {
            AppLog.debug("Metadata: \(metadata)")
        }
    }
}

// MARK: - Data Models

struct CrashReport: Codable {
    enum CrashType: String, Codable {
        case exception
        case signal
    }
    
    let type: CrashType
    let name: String
    let reason: String?
    let callStack: [String]
    let timestamp: Date
    let appVersion: String
    let osVersion: String
    
    init(type: CrashType, name: String, reason: String?, callStack: [String], timestamp: Date) {
        self.type = type
        self.name = name
        self.reason = reason
        self.callStack = callStack
        self.timestamp = timestamp
        self.appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
        self.osVersion = ProcessInfo.processInfo.operatingSystemVersionString
    }
}

struct ErrorReport {
    let error: Error
    let context: String?
    let timestamp: Date
    let appVersion: String
    let osVersion: String
    
    init(error: Error, context: String?, timestamp: Date) {
        self.error = error
        self.context = context
        self.timestamp = timestamp
        self.appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
        self.osVersion = ProcessInfo.processInfo.operatingSystemVersionString
    }
}