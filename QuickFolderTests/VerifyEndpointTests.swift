import XCTest
@testable import QuickFolder

final class VerifyEndpointTests: XCTestCase {
    func testLicenseManagerVerifyURL_HTTPS() {
        XCTAssertTrue(LemonSqueezyService.isValidVerifyURL(URL(string: "https://example.com/path")!))
        XCTAssertFalse(LemonSqueezyService.isValidVerifyURL(URL(string: "http://example.com/path")!))
    }

    func testLicenseManagerVerifyURL_HTTPS_inLicenseManager() {
        // The static function is private in LicenseManager; this test ensures our shared logic works via LemonSqueezyService
        XCTAssertTrue(LemonSqueezyService.isValidVerifyURL(URL(string: "https://api.example.com")!))
        XCTAssertFalse(LemonSqueezyService.isValidVerifyURL(URL(string: "http://api.example.com")!))
    }
}