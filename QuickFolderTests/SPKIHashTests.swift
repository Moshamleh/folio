import XCTest
@testable import QuickFolder
import Security

final class SPKIHashTests: XCTestCase {
    func testSPKIHashReturnsValueOrSkips() {
        // Create a dummy SecTrust using a self-signed cert from bundle if available
        // If unavailable, skip gracefully (CI-safe)
        guard let certURL = Bundle(for: Self.self).url(forResource: "test-cert", withExtension: "der"),
              let data = try? Data(contentsOf: certURL) as CFData,
              let cert = SecCertificateCreateWithData(nil, data) else {
            throw XCTSkip("No fixture certificate available; skipping SPKI hash test")
        }
        let policy = SecPolicyCreateBasicX509()
        var trust: SecTrust?
        XCTAssertEqual(SecTrustCreateWithCertificates(cert, policy, &trust), errSecSuccess)
        guard let t = trust else { return XCTFail("No trust") }

        let hash = SPKIHash.spkiSHA256Base64(for: t)
        XCTAssertNotNil(hash)
    }
}