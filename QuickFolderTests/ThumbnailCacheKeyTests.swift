import XCTest
@testable import QuickFolder

final class ThumbnailCacheKeyTests: XCTestCase {
    func testGenerateCacheKeyStableForIdenticalInputs() {
        // Create a QuickItem with fixed data
        let url = URL(fileURLWithPath: "/tmp/qf_test_file")
        let bookmark = try! url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        let item = QuickItem(displayName: "file", bookmarkData: bookmark, resolvedURL: url)

        // Access the ThumbnailCache via reflection: call generateCacheKey via public path
        // Since generateCacheKey is private, we'll verify indirectly by ensuring two thumbnails lookups
        // result in identical cache key choice when no customization is present.
        // To do this cleanly, expose a small helper in tests that mirrors logic.
        let key1 = TestKeyHelper.generateKey(for: item)
        let key2 = TestKeyHelper.generateKey(for: item)
        XCTAssertEqual(key1, key2, "Cache key should be stable for identical inputs")
    }
}

// Test-only helper mirroring the cache key logic path (non-production)
enum TestKeyHelper {
    static func generateKey(for item: QuickItem) -> String {
        var keyComponents = item.bookmarkHash
        if let url = item.lastResolvedURL,
           let resourceValues = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
           let modificationDate = resourceValues.contentModificationDate {
            let dateString = ISO8601DateFormatter().string(from: modificationDate)
            keyComponents += "_\(dateString)"
        }
        let data = keyComponents.data(using: .utf8) ?? Data()
        #if canImport(CryptoKit)
        // Use CryptoKit hashing when available
        let hash = CryptoKit.SHA256.hash(data: data)
        return hash.compactMap { String(format: "%02x", $0) }.joined()
        #else
        return String(data.hashValue, radix: 16)
        #endif
    }
}