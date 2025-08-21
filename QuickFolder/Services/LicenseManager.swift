import Foundation
import Security
#if canImport(CryptoKit)
import CryptoKit
#endif

// Temporary shims to allow building when VerifyClient.swift is not part of target sources.
// These are no-ops when online licensing is disabled via BuildConfig.
fileprivate struct LicenseStatusResult: Equatable {
    let isPro: Bool
    let isTrial: Bool
    let trialEndsAt: Date?
    let licenseKey: String?
}
fileprivate final class VerifyClient: NSObject {
    enum VCError: Error { case disabled }
    init(publicEd25519KeyBase64: String) {}
    func verify(verifyURL: URL, licenseKey: String, completion: @escaping (Result<LicenseStatusResult, VCError>) -> Void) {
        completion(.failure(.disabled))
    }
    func startTrial(startURL: URL, productID: String, days: Int, completion: @escaping (Result<LicenseStatusResult, VCError>) -> Void) {
        completion(.failure(.disabled))
    }
}

// Build configuration flags for gating licensing features
public enum BuildConfig {
    // Feature gates
    public static let enableLicensing = false
    public static let enableCloudflareVerify = false // legacy gate
    public static let licenseVerificationEnabled = false

    // Owner-provided configuration
    public static let checkoutURL = URL(string: "https://example.com/coming-soon") // placeholder
    public static let verifyURL: URL? = URL(string: "https://license.example.com/verify") // placeholder
    public static let startTrialURL: URL? = URL(string: "https://license.example.com/start-trial") // placeholder
    public static let lemonPublicKeyBase64: String? = nil // Base64 Ed25519 public key
    public static let pinnedKeyHashBase64: String? = nil // Base64 SPKI SHA256
    public static let startTrialProductID: String? = nil // Lemon product id
}

enum LicenseStatus: Equatable {
    case trial(daysLeft: Int)
    case pro(expiry: Date?)
    case free
    
    var isPro: Bool {
        switch self {
        case .pro, .trial:
            return true
        case .free:
            return false
        }
    }
    
    var displayText: String {
        switch self {
        case .trial(let daysLeft):
            return "Trial (\(daysLeft) days left)"
        case .pro(let expiry):
            if let expiry = expiry {
                let formatter = DateFormatter()
                formatter.dateStyle = .medium
                return "Pro (expires \(formatter.string(from: expiry)))"
            } else {
                return "Pro (lifetime)"
            }
        case .free:
            return "Free"
        }
    }
}

struct LicenseEntitlement: Codable {
    let licenseKey: String
    let email: String?
    let expiresAt: Date?
    let issuedAt: Date
    let signature: Data
    let nonce: String? // Phase 2: optional nonce echoed by server
    
    var isValid: Bool {
        if let expiry = expiresAt {
            return Date() < expiry
        }
        return true // Lifetime license
    }
}

class LicenseManager: ObservableObject {
    static let shared = LicenseManager()
    
    @Published var status: LicenseStatus = .free {
        didSet {
            NotificationCenter.default.post(name: .licenseChanged, object: nil, userInfo: ["isProEffective": isProEffective])
        }
    }
    
    // Local trial end timestamp (persisted)
    @Published var trialEndsAt: Date? {
        didSet {
            NotificationCenter.default.post(name: .licenseChanged, object: nil, userInfo: ["isProEffective": isProEffective])
        }
    }
    private var trialExpiryTimer: Timer?
    private var trialEndNotifiedThisRun = false
    
    private let keychainAccount = "com.grm.quickfolder.license"
    private let trialDuration: TimeInterval = 7 * 24 * 60 * 60 // 7 days
    private let offlineGracePeriod: TimeInterval = 24 * 60 * 60 // 24 hours grace
    
    // TODO: Owner to provide these constants
    private let LIC_PUBLIC_KEY = "<TO_BE_PROVIDED>" // Base64 encoded Ed25519 public key
    private let VERIFY_ENDPOINT = "<TO_BE_PROVIDED>" // License verification endpoint
    private let LIC_PINNED_KEY_HASH_BASE64 = "<TO_BE_PROVIDED>" // Base64 SHA256 of server certificate public key bytes
    
    private var trialStartDate: Date? {
        get {
            UserDefaults.standard.object(forKey: "trialStartDate") as? Date
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "trialStartDate")
        }
    }
    
    private var lastServerDate: Date? {
        get {
            UserDefaults.standard.object(forKey: "lastServerDate") as? Date
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "lastServerDate")
        }
    }
    
    private let defaults = UserDefaults.standard
    private let kLocalProKey = "license.isPro"
    private let kLocalVerifiedKey = "license.lastVerifiedAt"
    private let kTrialEndsAtKey = "license.trialEndsAt"
    private let trialKeychainAccount = "com.grm.quickfolder.license.trialEnd"
    private let trialUsedAccount = "com.grm.quickfolder.license.trialUsed"
    
    private init() {
        // Restore trialEndsAt from Keychain (preferred) or migrate from UserDefaults
        if let kc = loadTrialEndFromKeychain() {
            trialEndsAt = kc
        } else if let ts = defaults.object(forKey: kTrialEndsAtKey) as? Date {
            trialEndsAt = ts
            saveTrialEndToKeychain(ts)
            defaults.removeObject(forKey: kTrialEndsAtKey)
        }
        updateStatus()
        scheduleTrialExpiryCheck()
    }
    
    /// Schedules a one-shot timer to flip status when the trial ends; reschedules on date changes
    private func scheduleTrialExpiryCheck() {
        trialExpiryTimer?.invalidate()
        guard let end = trialEndsAt else { return }
        let delay = max(1, end.timeIntervalSinceNow)
        trialExpiryTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            self?.updateStatus()
        }
        RunLoop.main.add(trialExpiryTimer!, forMode: .common)
    }
    
    var isPro: Bool { status.isPro }
    var isProEffective: Bool {
        if isPro { return true }
        if let end = trialEndsAt { return Date() < end }
        return false
    }
    
    /// Gate an action behind Pro (or active trial). If not eligible, invoke `postUpgrade`.
    func requirePro(or postUpgrade: () -> Void, onPro: () -> Void) {
        if isProEffective { onPro() } else { postUpgrade() }
    }
    
    // Track B: startTrial via Lemon Squeezy API — one-time per user; no local-only trial allowed
    func startTrial(completion: @escaping (Result<Void, LicenseError>) -> Void) {
        guard BuildConfig.enableLicensing,
              BuildConfig.licenseVerificationEnabled,
              let startURL = BuildConfig.startTrialURL,
              let pubKey = BuildConfig.lemonPublicKeyBase64,
              let productID = BuildConfig.startTrialProductID else {
            AppLog.info("Trial start disabled via BuildConfig or missing constants")
            completion(.failure(.validationFailed))
            return
        }
        // If already have a trial or Pro, do nothing
        // Enforce one-time per user: if trialUsed flag exists, do not create again
        if hasUsedTrial() { completion(.failure(.validationFailed)); return }
        if isPro || (trialEndsAt != nil && Date() < (trialEndsAt!)) {
            completion(.success(())); return
        }
        let client = VerifyClient(publicEd25519KeyBase64: pubKey)
        client.startTrial(startURL: startURL, productID: productID, days: Int(trialDuration / (24*60*60))) { result in
            switch result {
            case .success(let status):
                DispatchQueue.main.async {
                    if let key = status.licenseKey { self.saveLicenseKey(key) }
                    if let end = status.trialEndsAt {
                        self.trialEndsAt = end
                        self.saveTrialEndToKeychain(end)
                    }
                    self.markTrialUsed()
                    self.defaults.set(Date(), forKey: self.kLocalVerifiedKey)
                    self.updateStatus()
                    NotificationCenter.default.post(name: .licenseChanged, object: nil, userInfo: ["isProEffective": self.isProEffective])
                    // Analytics: trial success (non-PII)
                    CrashReportingService.shared.reportEvent("trial_started", metadata: ["source": "license_manager"]) 
                    completion(.success(()))
                }
            case .failure:
                completion(.failure(.validationFailed))
            }
        }
    }

    // Back-compat entrypoint used earlier in onboarding; retain but route to server-based trial
    func startTrialIfNeeded() {
        startTrial { _ in }
    }
    
    func endTrialEarlyForDebug() {
        trialEndsAt = Date().addingTimeInterval(-3600)
        saveTrialEndToKeychain(trialEndsAt!)
        updateStatus()
    }
    
    func updateStatus() {
        // Local v1: prefer local flag; fallback to trial/free
        if defaults.bool(forKey: kLocalProKey) {
            status = .pro(expiry: nil)
            return
        }
        
        // Check for system clock tampering
        if let lastServer = lastServerDate, Date() < lastServer {
            AppLog.error("System clock appears to be backdated, falling back to Free")
            status = .free
            return
        }
        
        // Check for cached Pro license first (future online path)
        if let entitlement = getCachedEntitlement(), entitlement.isValid {
            // Check if we need to validate online (if past grace period)
            if let lastServer = lastServerDate,
               Date().timeIntervalSince(lastServer) > offlineGracePeriod {
                // Try to validate online, but don't block if offline
                validateOnline(licenseKey: entitlement.licenseKey) { success in
                    if !success {
                        AppLog.debug("Online validation failed, using cached license within grace period")
                    }
                }
            }
            status = .pro(expiry: entitlement.expiresAt)
            return
        }
        
        // Check trial status (new effective trial model)
        if let end = trialEndsAt {
            let now = Date()
            if now < end {
                let daysLeft = max(1, Int(ceil(end.timeIntervalSince(now) / (24 * 60 * 60))))
                status = .trial(daysLeft: daysLeft)
                return
            } else {
                // Expired — clear and politely inform once per run
                trialEndsAt = nil
                defaults.removeObject(forKey: kTrialEndsAtKey)
                status = .free
                if !trialEndNotifiedThisRun {
                    InfoHUDCenter.info("Trial ended — you can keep using Free, or upgrade to Pro anytime.")
                    trialEndNotifiedThisRun = true
                }
                return
            }
        }
        
        // Default to free
        status = .free
    }
    
    // Keychain helpers for trial metadata
    private func saveTrialEndToKeychain(_ date: Date) {
        let ts = date.timeIntervalSince1970
        let bytes = withUnsafeBytes(of: ts.bitPattern.littleEndian, Array.init)
        let add: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: trialKeychainAccount,
            kSecValueData as String: Data(bytes)
        ]
        SecItemDelete(add as CFDictionary)
        SecItemAdd(add as CFDictionary, nil)
    }
    private func loadTrialEndFromKeychain() -> Date? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: trialKeychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var out: CFTypeRef?
        let st = SecItemCopyMatching(q as CFDictionary, &out)
        guard st == errSecSuccess, let data = out as? Data, data.count == 8 else { return nil }
        let bitPattern = data.withUnsafeBytes { $0.load(as: UInt64.self) }
        let ts = TimeInterval(bitPattern.littleEndian)
        return Date(timeIntervalSince1970: ts)
    }
    private func markTrialUsed() {
        let add: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: trialUsedAccount,
            kSecValueData as String: Data([1])
        ]
        SecItemDelete(add as CFDictionary)
        SecItemAdd(add as CFDictionary, nil)
    }
    private func hasUsedTrial() -> Bool {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: trialUsedAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var out: CFTypeRef?
        let st = SecItemCopyMatching(q as CFDictionary, &out)
        return st == errSecSuccess
    }
    
    func activate(licenseKey: String, completion: @escaping (Result<Void, LicenseError>) -> Void) {
        let trimmed = licenseKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            completion(.failure(.invalidKey))
            return
        }
        
        // Local, offline-friendly v1: accept debug keys starting with QF-
        if trimmed.hasPrefix("QF-") {
            defaults.set(true, forKey: kLocalProKey)
            defaults.set(Date(), forKey: kLocalVerifiedKey)
            status = .pro(expiry: nil)
            completion(.success(()))
            return
        }
        
        // Fallback to online (disabled by default via BuildConfig)
        validateOnline(licenseKey: trimmed) { success in
            DispatchQueue.main.async {
                if success {
                    self.updateStatus()
                    // Analytics: upgrade completion (non-PII)
                    CrashReportingService.shared.reportEvent("upgrade_completed", metadata: ["source": "license_manager"])
                    completion(.success(()))
                } else {
                    completion(.failure(.validationFailed))
                }
            }
        }
    }
    
    private static func isValidVerifyURL(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https"
    }

    // Track B: Use VerifyClient (Lemon Squeezy) when enabled
    private func validateOnline(licenseKey: String, completion: @escaping (Bool) -> Void) {
        // BuildConfig gates: disable online validation if off
        guard BuildConfig.enableLicensing, BuildConfig.licenseVerificationEnabled,
              let verifyURL = BuildConfig.verifyURL,
              let pubKey = BuildConfig.lemonPublicKeyBase64 else {
            AppLog.info("Online validation disabled via BuildConfig or missing constants")
            completion(false)
            return
        }

        let client = VerifyClient(publicEd25519KeyBase64: pubKey)
        client.verify(verifyURL: verifyURL, licenseKey: licenseKey) { result in
            switch result {
            case .success(let status):
                DispatchQueue.main.async {
                    // Update local status and cache key metadata
                    if let end = status.trialEndsAt {
                        self.trialEndsAt = end
                        self.saveTrialEndToKeychain(end)
                    }
                    if status.isPro {
                        self.defaults.set(true, forKey: self.kLocalProKey)
                    }
                    self.defaults.set(Date(), forKey: self.kLocalVerifiedKey)
                    self.updateStatus()
                    NotificationCenter.default.post(name: .licenseChanged, object: nil, userInfo: ["isProEffective": self.isProEffective])
                    completion(status.isPro || status.isTrial)
                }
            case .failure(let err):
                AppLog.error("VerifyClient error: \(err)")
                completion(false)
            }
        }
    }
    
    private func verifyToken(data: Data) -> LicenseEntitlement? {
        guard let publicKeyData = Data(base64Encoded: LIC_PUBLIC_KEY) else {
            AppLog.error("Invalid public key format for license verification")
            return nil
        }
        
        do {
            let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: publicKeyData)
            
            // Token format: [payload_length:4][payload][signature:64]
            guard data.count >= 68 else { // 4 + minimum payload + 64
                AppLog.error("Token too short")
                return nil
            }
            
            let payloadLength = data.prefix(4).withUnsafeBytes { $0.load(as: UInt32.self) }
            let payloadEndIndex = 4 + Int(payloadLength)
            
            guard payloadEndIndex + 64 == data.count else {
                AppLog.error("Invalid token structure")
                return nil
            }
            
            let payload = data[4..<payloadEndIndex]
            let signature = data[payloadEndIndex...]
            
            // Verify signature
            if publicKey.isValidSignature(signature, for: payload) {
                // Parse payload as JSON
                let entitlement = try JSONDecoder().decode(LicenseEntitlement.self, from: payload)
                return entitlement
            } else {
                AppLog.error("Invalid license signature")
                return nil
            }
        } catch {
            AppLog.error("Token verification error: \(error.localizedDescription)")
            return nil
        }
    }
    
    private func cacheEntitlement(_ entitlement: LicenseEntitlement) {
        do {
            let data = try JSONEncoder().encode(entitlement)
            let encryptedData = try EntitlementCrypto.encrypt(data)
            
            let addQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrAccount as String: keychainAccount,
                kSecValueData as String: encryptedData
            ]
            
            // Delete existing item before adding
            SecItemDelete(addQuery as CFDictionary)
            
            let status = SecItemAdd(addQuery as CFDictionary, nil)
            if status != errSecSuccess {
                AppLog.error("Failed to cache license: status=\(status)")
            }
        } catch {
            AppLog.error("Failed to cache entitlement: \(error.localizedDescription)")
        }
    }
    
    private func getCachedEntitlement() -> LicenseEntitlement? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        guard status == errSecSuccess,
              let storedBlob = result as? Data else {
            return nil
        }
        
        do {
            // Attempt migration from legacy to AES-GCM if needed
            let possiblyMigrated = try EntitlementCrypto.migrateIfNeeded(storedBlob)
            if possiblyMigrated != storedBlob {
                // Overwrite with migrated blob
                let updateQuery: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrAccount as String: keychainAccount
                ]
                SecItemDelete(updateQuery as CFDictionary)
                let addQuery: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrAccount as String: keychainAccount,
                    kSecValueData as String: possiblyMigrated
                ]
                SecItemAdd(addQuery as CFDictionary, nil)
            }
            let decryptedData = try EntitlementCrypto.decrypt(possiblyMigrated)
            return try JSONDecoder().decode(LicenseEntitlement.self, from: decryptedData)
        } catch {
            AppLog.error("Failed to decode cached entitlement: \(error.localizedDescription)")
            return nil
        }
    }
    
    // Persist issued license key in Keychain (separate from entitlement blob)
    private func saveLicenseKey(_ key: String) {
        let add: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: keychainAccount + ".key",
            kSecValueData as String: Data(key.utf8)
        ]
        SecItemDelete(add as CFDictionary)
        SecItemAdd(add as CFDictionary, nil)
    }

    func clearLicense() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: keychainAccount
        ]
        
        SecItemDelete(query as CFDictionary)
        lastServerDate = nil
        updateStatus()
    }
}

enum LicenseError: LocalizedError {
    case invalidKey
    case validationFailed
    case networkError
    case decryptionFailed
    
    var errorDescription: String? {
        switch self {
        case .invalidKey:
            return "Invalid license key format"
        case .validationFailed:
            return "License key could not be validated"
        case .networkError:
            return "Network error during validation"
        case .decryptionFailed:
            return "Failed to decrypt cached license"
        }
    }
}