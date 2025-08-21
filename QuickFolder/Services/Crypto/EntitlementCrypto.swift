import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

enum EntitlementCrypto {
    struct Box: Codable {
        let nonce: Data
        let ciphertext: Data
        let tag: Data
        let createdAt: Date
        let version: Int
    }

    static func encrypt(_ plain: Data) throws -> Data {
        #if canImport(CryptoKit)
        let keyData = try KeychainKeyStore.loadOrCreateKey()
        let key = SymmetricKey(data: keyData)
        let sealed = try AES.GCM.seal(plain, using: key)
        let box = Box(
            nonce: sealed.nonce.withUnsafeBytes { Data($0) },
            ciphertext: sealed.ciphertext,
            tag: sealed.tag,
            createdAt: Date(),
            version: 1
        )
        return try JSONEncoder().encode(box)
        #else
        // Fallback for old toolchains: store plaintext (only in DEBUG builds ideally)
        return plain
        #endif
    }

    static func decrypt(_ blob: Data) throws -> Data {
        // Try AES-GCM box first
        if let box = try? JSONDecoder().decode(Box.self, from: blob) {
            #if canImport(CryptoKit)
            let keyData = try KeychainKeyStore.loadOrCreateKey()
            let key = SymmetricKey(data: keyData)
            let sealed = try AES.GCM.SealedBox(
                nonce: try AES.GCM.Nonce(data: box.nonce),
                ciphertext: box.ciphertext,
                tag: box.tag
            )
            return try AES.GCM.open(sealed, using: key)
            #else
            throw NSError(domain: "EntitlementCrypto", code: -1)
            #endif
        }

        // Legacy base64: decode and return
        if let legacy = Data(base64Encoded: blob) {
            return legacy
        }
        // Plain JSON fallback
        return blob
    }

    static func migrateIfNeeded(_ stored: Data) throws -> Data {
        // If parsing as AES-GCM box works, no migration
        if (try? JSONDecoder().decode(Box.self, from: stored)) != nil {
            return stored
        }
        // Otherwise, decrypt legacy then re-encrypt into AES-GCM
        let legacyPlain = try decrypt(stored)
        return try encrypt(legacyPlain)
    }
}