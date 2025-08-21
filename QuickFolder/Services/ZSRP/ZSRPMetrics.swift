import Foundation
import OSLog

enum ZSRPMetricsLog {
    static let logger = Logger(subsystem: "com.grm.quickfolder", category: "zsrp")
}

struct ZSRPMetrics {
    enum DecisionType: String { case auto, manual, none }
    var decision: DecisionType
    var bestScore: Double
    var gap: Double
    var msToDecision: Int
    var candCount: Int
    var blobBytes: Int

    func logDebug() {
        ZSRPMetricsLog.logger.debug("ZSRP decision=\(self.decision.rawValue, privacy: .public) best=\(self.bestScore, privacy: .public) gap=\(self.gap, privacy: .public) ms=\(self.msToDecision, privacy: .public) cands=\(self.candCount, privacy: .public) blob=\(self.blobBytes, privacy: .public)")
    }
}

enum ZSRPPrivacyGuard {
    // Light defense-in-depth: verify no plaintext path segments present
    static func assertNoPlaintextInCBOR(_ data: Data) -> Bool {
        // Parse via MiniCBOR; ensure no string value contains '/' or '\\'
        guard let any = try? MiniCBOR.decode(data) else { return true } // if undecodable, we'll pass and let caller handle
        return scan(any)
    }

    private static func scan(_ any: Any) -> Bool {
        if let s = any as? String { return !(s.contains("/") || s.contains("\\")) }
        if let map = any as? [String: Any] { return map.values.allSatisfy { scan($0) } }
        if let arr = any as? [Any] { return arr.allSatisfy { scan($0) } }
        return true
    }
}