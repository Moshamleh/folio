import Foundation
import Security
#if canImport(CryptoKit)
import CryptoKit
#endif

// Result model for verification
struct LicenseStatusResult: Equatable {
    let isPro: Bool
    let isTrial: Bool
    let trialEndsAt: Date?
    let licenseKey: String?
}

/// A tiny client to verify licenses and create trials via Lemon Squeezy
/// - Network: HTTPS only
/// - Security: TLS public key pinning via PinsConfig or legacy hash
/// - Crypto: Ed25519 signature verification for payloads signed by Lemon Squeezy (owner provides public key)
final class VerifyClient: NSObject {
    enum VCError: Error { case invalidURL, badHTTP(Int), transport(String), badFormat, cryptoVerifyFailed }

    private let session: URLSession
    private let publicEd25519KeyBase64: String

    init(publicEd25519KeyBase64: String) {
        self.publicEd25519KeyBase64 = publicEd25519KeyBase64
        // Build pinned session
        let config = URLSessionConfiguration.ephemeral
        if PinsConfig.enabled || (BuildConfig.pinnedKeyHashBase64?.isEmpty == false) {
            let delegate = PinningDelegate(pinnedKeyHashBase64: BuildConfig.pinnedKeyHashBase64 ?? "ignored")
            self.session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        } else {
            self.session = URLSession(configuration: config)
        }
        super.init()
    }

    // MARK: - Verify existing license key
    func verify(verifyURL: URL, licenseKey: String, completion: @escaping (Result<LicenseStatusResult, VCError>) -> Void) {
        guard verifyURL.scheme?.lowercased() == "https" else { completion(.failure(.invalidURL)); return }

        var req = URLRequest(url: verifyURL)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let clientNonce = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let body: [String: Any] = [
            "license_key": licenseKey,
            "nonce": clientNonce
        ]
        do { req.httpBody = try JSONSerialization.data(withJSONObject: body) } catch {
            completion(.failure(.badFormat)); return
        }

        session.dataTask(with: req) { [weak self] data, resp, err in
            guard let self = self else { return }
            if let err = err { completion(.failure(.transport(err.localizedDescription))); return }
            guard let http = resp as? HTTPURLResponse else { completion(.failure(.badFormat)); return }
            guard (200...299).contains(http.statusCode), let data = data else {
                completion(.failure(.badHTTP(http.statusCode))); return
            }
            do {
                guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let tokenBase64 = json["token"] as? String,
                      let token = Data(base64Encoded: tokenBase64) else {
                    completion(.failure(.badFormat)); return
                }
                // Token format: [payload_length:4][payload][signature:64]
                guard token.count >= 68 else { completion(.failure(.badFormat)); return }
                let payloadLength = token.prefix(4).withUnsafeBytes { $0.load(as: UInt32.self) }
                let payloadEnd = 4 + Int(payloadLength)
                guard payloadEnd + 64 == token.count else { completion(.failure(.badFormat)); return }
                let payload = token[4..<payloadEnd]
                let signature = token[payloadEnd...]

                // Verify signature
                guard let pubKeyData = Data(base64Encoded: self.publicEd25519KeyBase64) else { completion(.failure(.badFormat)); return }
                #if canImport(CryptoKit)
                do {
                    let pub = try Curve25519.Signing.PublicKey(rawRepresentation: pubKeyData)
                    guard pub.isValidSignature(signature, for: payload) else { completion(.failure(.cryptoVerifyFailed)); return }
                } catch { completion(.failure(.cryptoVerifyFailed)); return }
                #else
                // Without CryptoKit we cannot verify; fail closed
                completion(.failure(.cryptoVerifyFailed)); return
                #endif

                // Parse payload
                guard let obj = try JSONSerialization.jsonObject(with: payload) as? [String: Any] else {
                    completion(.failure(.badFormat)); return
                }
                // Expected fields (example): { is_pro, is_trial, trial_ends_at, license_key, nonce }
                // Nonce check if server echoes it
                if let echoed = obj["nonce"] as? String, echoed != clientNonce { completion(.failure(.badFormat)); return }

                let isPro = (obj["is_pro"] as? Bool) ?? false
                let isTrial = (obj["is_trial"] as? Bool) ?? false
                var trialEndsAt: Date? = nil
                if let ts = obj["trial_ends_at"] as? TimeInterval { trialEndsAt = Date(timeIntervalSince1970: ts) }
                let licenseKey = obj["license_key"] as? String
                completion(.success(.init(isPro: isPro, isTrial: isTrial, trialEndsAt: trialEndsAt, licenseKey: licenseKey)))
            } catch {
                completion(.failure(.badFormat))
            }
        }.resume()
    }

    // MARK: - Start trial (no payment)
    // Server is expected to issue a license and set trial days; response should mirror verify() format
    func startTrial(startURL: URL, productID: String, days: Int, completion: @escaping (Result<LicenseStatusResult, VCError>) -> Void) {
        guard startURL.scheme?.lowercased() == "https" else { completion(.failure(.invalidURL)); return }
        var req = URLRequest(url: startURL)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let clientNonce = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let body: [String: Any] = [
            "product_id": productID,
            "trial_days": days,
            "options": [
                "collect_billing_address": false,
                "collect_payment_method": false
            ],
            "nonce": clientNonce
        ]
        do { req.httpBody = try JSONSerialization.data(withJSONObject: body) } catch { completion(.failure(.badFormat)); return }

        session.dataTask(with: req) { [weak self] data, resp, err in
            guard let self = self else { return }
            if let err = err { completion(.failure(.transport(err.localizedDescription))); return }
            guard let http = resp as? HTTPURLResponse else { completion(.failure(.badFormat)); return }
            guard (200...299).contains(http.statusCode), let data = data else {
                completion(.failure(.badHTTP(http.statusCode))); return
            }
            // Reuse the same token verification path as verify()
            do {
                guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let tokenBase64 = json["token"] as? String,
                      let token = Data(base64Encoded: tokenBase64) else {
                    completion(.failure(.badFormat)); return
                }
                guard token.count >= 68 else { completion(.failure(.badFormat)); return }
                let payloadLength = token.prefix(4).withUnsafeBytes { $0.load(as: UInt32.self) }
                let payloadEnd = 4 + Int(payloadLength)
                guard payloadEnd + 64 == token.count else { completion(.failure(.badFormat)); return }
                let payload = token[4..<payloadEnd]
                let signature = token[payloadEnd...]

                guard let pubKeyData = Data(base64Encoded: self.publicEd25519KeyBase64) else { completion(.failure(.badFormat)); return }
                #if canImport(CryptoKit)
                do {
                    let pub = try Curve25519.Signing.PublicKey(rawRepresentation: pubKeyData)
                    guard pub.isValidSignature(signature, for: payload) else { completion(.failure(.cryptoVerifyFailed)); return }
                } catch { completion(.failure(.cryptoVerifyFailed)); return }
                #else
                completion(.failure(.cryptoVerifyFailed)); return
                #endif

                guard let obj = try JSONSerialization.jsonObject(with: payload) as? [String: Any] else {
                    completion(.failure(.badFormat)); return
                }
                if let echoed = obj["nonce"] as? String, echoed != clientNonce { completion(.failure(.badFormat)); return }
                let isPro = (obj["is_pro"] as? Bool) ?? false
                let isTrial = (obj["is_trial"] as? Bool) ?? false
                var trialEndsAt: Date? = nil
                if let ts = obj["trial_ends_at"] as? TimeInterval { trialEndsAt = Date(timeIntervalSince1970: ts) }
                let licenseKey = obj["license_key"] as? String
                completion(.success(.init(isPro: isPro, isTrial: isTrial, trialEndsAt: trialEndsAt, licenseKey: licenseKey)))
            } catch { completion(.failure(.badFormat)) }
        }.resume()
    }
}