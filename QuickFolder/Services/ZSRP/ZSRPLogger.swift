import Foundation
import OSLog
import CryptoKit

// Privacy-safe diagnostics for ZSRP. Disabled by default; gated by AppConfig.debugLogZSRP.
enum ZSRPLogger {
    private static let log = OSLog(subsystem: "com.grm.quickfolder", category: "zsrp")
    static var enabled: Bool { AppConfig.shared.debugLogZSRP }

    static func id(for url: URL, nonce: Data) -> String {
        // anonymized handle: first 4 bytes of sha256(nonce || path)
        var data = Data()
        data.append(nonce)
        data.append(url.path.data(using: .utf8) ?? Data())
        let h = SHA256.hash(data: data)
        return h.prefix(4).map { String(format: "%02x", $0) }.joined()
    }

    static func searchStart(candidateLimit: Int) {
        guard enabled else { return }
        os_log("search_start limit=%{public}d", log: log, type: .info, candidateLimit)
    }

    static func searchEnd(candidateCount: Int, ms: Int) {
        guard enabled else { return }
        os_log("search_end count=%{public}d ms=%{public}d", log: log, type: .info, candidateCount, ms)
    }

    static func scoreComponents(id: String, seg: String, ext: Double, szq: Double, hour: Double, name: Bool, total: Double) {
        guard enabled else { return }
        os_log("score id=%{public}@ seg=%{public}@ ext=%.3f szq=%.3f hour=%.3f name=%{public}@ total=%.3f",
               log: log, type: .debug, id, seg, ext, szq, hour, name ? "y" : "n", total)
    }

    static func decision(_ type: String, best: Double, gap: Double, chosen: String?) {
        guard enabled else { return }
        os_log("decision type=%{public}@ best=%.3f gap=%.3f chosen=%{public}@",
               log: log, type: .info, type, best, gap, chosen ?? "-")
    }
}