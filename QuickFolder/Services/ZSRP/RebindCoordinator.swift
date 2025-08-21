import Foundation
import CloudKit
import CoreSpotlight
import AppKit
import OSLog

public enum RebindDecision {
    case auto(URL, score: Double)
    case manual([RebindCandidate])
}

public struct RebindCandidate {
    public let url: URL
    public let sig: DirSignature
    public var score: Double
    public var breakdown: RebindScorer.Breakdown?
}

public final class RebindCoordinator {
    public static let shared = RebindCoordinator()

    private init() {}

    // Entry: try to suggest rebind for a given QuickItem
    func suggestRebind(for item: QuickItem, completion: @escaping (RebindDecision?) -> Void) {
        guard AppConfig.shared.experimentalZSRP else { completion(nil); return }

        // Get portable states from SyncLite public API
        SyncLite.shared.fetchLatestPortableState { [self] state in
            guard let state = state else { completion(nil); return }
            // Find closest pin entry by name (fallback: first)
            let pin = state.pins.first { $0.name.caseInsensitiveCompare(item.effectiveDisplayName) == .orderedSame } ?? state.pins.first
            guard let pin else { completion(nil); return }

            // Pull or build ZSRP payload for this pin. For v0.1 we store in UserDefaults sidecar for minimal diffs.
            let nonce: Data
            let remoteSig: DirSignature
            if let payload = pin.zsrpPayload() {
                nonce = payload.nonce
                remoteSig = payload.sig
            } else {
                // If absent, and we still have a valid local path, compute and store for next sync
                if let local = BookmarkStore.shared.resolveBookmark(item.bookmarkData) {
                    let n = randomNonce()
                    let s = DirSignatureService.computeSignature(for: local, nonce: n)
                    pin.storeZSRPPayload(nonce: n, sig: s)
                    nonce = n; remoteSig = s
                } else { completion(nil); return }
            }

            self.findLocalFolderCandidates(hintName: pin.name) { urls in
                DispatchQueue.global(qos: .userInitiated).async {
                    var cands: [RebindCandidate] = []
                    let t0 = DispatchTime.now().uptimeNanoseconds
                    ZSRPLogger.searchStart(candidateLimit: min(100, urls.count))
                    for u in urls.prefix(100) {
                        let sig = DirSignatureService.computeSignature(for: u, nonce: nonce)
                        let breakdown = RebindScorer.compute(remote: remoteSig, local: sig, pinNameHint: pin.name)
                        let anon = ZSRPLogger.id(for: u, nonce: nonce)
                        ZSRPLogger.scoreComponents(id: anon, seg: breakdown.segmentsMatched, ext: breakdown.extSimilarity, szq: breakdown.sizeQuantiles, hour: breakdown.hourCorrelation, name: breakdown.nameHint, total: breakdown.total)
                        cands.append(RebindCandidate(url: u, sig: sig, score: breakdown.total, breakdown: breakdown))
                    }
                    cands.sort { $0.score > $1.score }
                    let best = cands.first
                    let second = cands.dropFirst().first
                    let dtMs = Int((Double(DispatchTime.now().uptimeNanoseconds - t0) / 1_000_000.0).rounded())
                    ZSRPLogger.searchEnd(candidateCount: cands.count, ms: dtMs)
                    if let best = best, best.score >= 0.85, (best.score - (second?.score ?? 0)) >= 0.10 {
                        let chosen = ZSRPLogger.id(for: best.url, nonce: nonce)
                        ZSRPLogger.decision("auto", best: best.score, gap: best.score - (second?.score ?? 0), chosen: chosen)
                        DispatchQueue.main.async { completion(.auto(best.url, score: best.score)) }
                    } else {
                        if let b = best { ZSRPLogger.decision("manual", best: b.score, gap: b.score - (second?.score ?? 0), chosen: nil) }
                        DispatchQueue.main.async { completion(.manual(Array(cands.prefix(3)))) }
                    }
                }
            }
        }
    }

    // MARK: - Helpers
    private func findLocalFolderCandidates(hintName: String, completion: @escaping ([URL]) -> Void) {
        // Prefer Spotlight by prefix name
        LocalSpotlightSearch.shared.searchFolders(matching: hintName, limit: 80) { urls in
            if urls.isEmpty {
                let home = FileManager.default.homeDirectoryForCurrentUser
                let defaults = ["Documents", "Downloads", "Desktop", "Projects", "Work"].map { home.appendingPathComponent($0) }
                completion(defaults.filter { FileManager.default.fileExists(atPath: $0.path) })
            } else {
                completion(urls)
            }
        }
    }

    private func randomNonce() -> Data {
        var bytes = [UInt8](repeating: 0, count: 16)
        let ok = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        if ok == errSecSuccess { return Data(bytes) }
        return Data((0..<16).map { _ in UInt8.random(in: 0...255) })
    }
}

// MARK: - QFPinPortable sidecar
extension QFPinPortable {
    func zsrpPayload() -> (nonce: Data, sig: DirSignature)? {
        let key = "zsrp_" + pathString
        guard let pack = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? ZSRPCodec.decodePayload(pack)
    }

    func storeZSRPPayload(nonce: Data, sig: DirSignature) {
        let key = "zsrp_" + pathString
        if let data = try? ZSRPCodec.encodePayload(nonce: nonce, sig: sig) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - Note: Shared ZSRPCodec lives in Services/ZSRP/ZSRPCodec.swift

private extension Array {
    subscript(safe index: Int) -> Element? { (indices).contains(index) ? self[index] : nil }
}