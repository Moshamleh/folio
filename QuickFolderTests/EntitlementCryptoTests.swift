import XCTest
@testable import QuickFolder

final class EntitlementCryptoTests: XCTestCase {
    func testAESGCM_RoundTrip() throws {
        let plain = "{\"k\":\"v\"}".data(using: .utf8)!
        let enc = try EntitlementCrypto.encrypt(plain)
        let dec = try EntitlementCrypto.decrypt(enc)
        XCTAssertEqual(dec, plain)
    }

    func testLegacyMigration() throws {
        let legacy = "{\"legacy\":true}".data(using: .utf8)!
        let legacyBlob = legacy.base64EncodedData()
        let migrated = try EntitlementCrypto.migrateIfNeeded(legacyBlob)
        // After migration, stored blob should be AES-GCM (decodable as Box) and decrypt to legacy
        let decrypted = try EntitlementCrypto.decrypt(migrated)
        XCTAssertEqual(decrypted, legacy)
    }
}