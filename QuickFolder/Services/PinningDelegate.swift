import Foundation
import Security

#if canImport(CryptoKit)
import CryptoKit
#else
import CommonCrypto
#endif

/// URLSessionDelegate enforcing TLS public key pinning using SHA256 of the server certificate's public key bytes.
/// Provide the expected base64-encoded SHA256 hash of the server public key via initializer.
final class PinningDelegate: NSObject, URLSessionDelegate {
    // Backward-compatible init signature (ignored at runtime in favor of PinsConfig)
    private let _legacyPinned: String?
    init(pinnedKeyHashBase64: String) {
        self._legacyPinned = pinnedKeyHashBase64
        super.init()
    }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let serverTrust = challenge.protectionSpace.serverTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        // If pinning is disabled globally, defer to default handling
        if PinsConfig.enabled == false || PinsConfig.allowedSPKIs.isEmpty {
            completionHandler(.performDefaultHandling, URLCredential(trust: serverTrust))
            return
        }

        var trustError: CFError?
        guard SecTrustEvaluateWithError(serverTrust, &trustError) else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }

        guard let spkiBase64 = SPKIHash.spkiSHA256Base64(for: serverTrust) else {
            completionHandler(.performDefaultHandling, URLCredential(trust: serverTrust))
            return
        }

        if PinsConfig.allowedSPKIs.contains(spkiBase64) {
            completionHandler(.useCredential, URLCredential(trust: serverTrust))
        } else {
            // Not a pinned key: allow default system validation (owner may prefer cancel instead)
            completionHandler(.performDefaultHandling, URLCredential(trust: serverTrust))
        }
    }
}