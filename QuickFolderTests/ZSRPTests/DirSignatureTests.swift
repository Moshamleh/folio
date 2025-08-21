import XCTest
@testable import QuickFolder

final class DirSignatureTests: XCTestCase {
    func testCBORRoundTrip() throws {
        let sig = DirSignature(v: 1,
                               segHashes: [Data([1,2,3,4,5,6,7,8])],
                               extHist: Array(repeating: 1, count: 10),
                               sizeQuantiles: (123,456,789),
                               mtimeBuckets: Array(repeating: 2, count: 24),
                               topKHashes: [Data([9,8,7,6,5,4,3,2])],
                               volHint: 1)
        let data = try MiniCBOR.encode(sig)
        let sig2 = try MiniCBOR.decode(data)
        XCTAssertEqual(sig.v, sig2.v)
        XCTAssertEqual(sig.segHashes, sig2.segHashes)
        XCTAssertEqual(sig.extHist, sig2.extHist)
        XCTAssertEqual(sig.sizeQuantiles.0, sig2.sizeQuantiles.0)
        XCTAssertEqual(sig.sizeQuantiles.1, sig2.sizeQuantiles.1)
        XCTAssertEqual(sig.sizeQuantiles.2, sig2.sizeQuantiles.2)
        XCTAssertEqual(sig.mtimeBuckets, sig2.mtimeBuckets)
        XCTAssertEqual(sig.topKHashes, sig2.topKHashes)
        XCTAssertEqual(sig.volHint, sig2.volHint)
    }

    func testSignatureStability() throws {
        let tmp = try! createTempDir()
        defer { try? FileManager.default.removeItem(at: tmp) }
        // create small files
        for i in 0..<5 {
            let url = tmp.appendingPathComponent("f\(i).txt")
            try "x".write(to: url, atomically: true, encoding: .utf8)
        }
        let nonce = Data((0..<16).map { _ in UInt8(42) })
        let s1 = DirSignatureService.computeSignature(for: tmp, nonce: nonce)
        let s2 = DirSignatureService.computeSignature(for: tmp, nonce: nonce)
        XCTAssertEqual(try MiniCBOR.encode(s1), try MiniCBOR.encode(s2))
    }

    func testScorerMonotonicity() throws {
        // Remote with two segments
        let base = DirSignature(v: 1,
                                segHashes: [Data(repeating: 1, count: 8), Data(repeating: 2, count: 8)],
                                extHist: Array(repeating: 1, count: 10),
                                sizeQuantiles: (1,2,3),
                                mtimeBuckets: Array(repeating: 1, count: 24),
                                topKHashes: [], volHint: 0)
        let less = DirSignature(v: 1, segHashes: [Data(repeating: 1, count: 8)], extHist: base.extHist, sizeQuantiles: base.sizeQuantiles, mtimeBuckets: base.mtimeBuckets, topKHashes: [], volHint: 0)
        let more = DirSignature(v: 1, segHashes: base.segHashes, extHist: base.extHist, sizeQuantiles: base.sizeQuantiles, mtimeBuckets: base.mtimeBuckets, topKHashes: [], volHint: 0)
        let sLess = RebindScorer.score(remote: base, local: less, pinNameHint: nil)
        let sMore = RebindScorer.score(remote: base, local: more, pinNameHint: nil)
        XCTAssertGreaterThan(sMore, sLess)
    }

    func testPrivacyGuardNoPlaintext() throws {
        // Craft a bogus CBOR containing a string with '/'
        // Map {"x":"/Users/alice"}
        var d = Data()
        d.append(0xA1) // map 1
        d.append(0x61) // text 1
        d.append(0x78) // 'x'
        let s = "/Users/alice".data(using: .utf8)!
        d.append(0x6B) // text 11
        d.append(contentsOf: s)
        XCTAssertFalse(ZSRPPrivacyGuard.assertNoPlaintextInCBOR(d))
    }

    // Helpers
    private func createTempDir() throws -> URL {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}