import Foundation
import Security
#if canImport(CryptoKit)
import CryptoKit
#endif
import CommonCrypto

/// Computes SPKI SHA-256 (Base64) for a server trust
enum SPKIHash {
    static func spkiSHA256Base64(for trust: SecTrust) -> String? {
        if #available(macOS 12.0, *) {
            guard let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate], let cert = chain.first else { return nil }
            guard let spki = copySPKI(from: cert) else { return nil }
            #if canImport(CryptoKit)
            let digest = SHA256.hash(data: spki)
            return Data(digest).base64EncodedString()
            #else
            var dig = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
            spki.withUnsafeBytes { rawBuf in
                _ = CC_SHA256(rawBuf.baseAddress, CC_LONG(spki.count), &dig)
            }
            return Data(dig).base64EncodedString()
            #endif
        } else {
            guard let cert = SecTrustGetCertificateAtIndex(trust, 0) else { return nil }
            guard let spki = copySPKI(from: cert) else { return nil }
            #if canImport(CryptoKit)
            let digest = SHA256.hash(data: spki)
            return Data(digest).base64EncodedString()
            #else
            var dig = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
            spki.withUnsafeBytes { rawBuf in
                _ = CC_SHA256(rawBuf.baseAddress, CC_LONG(spki.count), &dig)
            }
            return Data(dig).base64EncodedString()
            #endif
        }
    }

    /// Extracts the public key external representation from the certificate
    private static func copySPKI(from cert: SecCertificate) -> Data? {
        // Create a temporary trust to obtain a key handle if needed
        let policy = SecPolicyCreateBasicX509()
        var tmpTrust: SecTrust?
        let trustStatus = SecTrustCreateWithCertificates(cert, policy, &tmpTrust)
        guard trustStatus == errSecSuccess, let t = tmpTrust, let key = SecTrustCopyKey(t) else { return nil }
        var err: Unmanaged<CFError>?
        guard let data = SecKeyCopyExternalRepresentation(key, &err) as Data? else { return nil }
        return data
    }
}