import Foundation
import AppKit

// Lightweight, rate-limited toast helper for Sync Lite
final class SyncLiteToaster {
    static let shared = SyncLiteToaster()
    private init() {}
    private var lastShownAt: [String: Date] = [:]
    private let queue = DispatchQueue(label: "sync.toaster")

    func toastOnce(key: String, kind: InfoHUDModel.Kind, text: String) {
        queue.async {
            if self.lastShownAt[key] == nil {
                self.lastShownAt[key] = Date()
                DispatchQueue.main.async { InfoHUDCenter.post(kind, text) }
            }
        }
    }

    func toastMergeApplied(changes: Int) {
        guard changes > 0 else { return }
        // Rate limit to one toast per 5 seconds
        let key = "merge"
        let now = Date()
        var shouldShow = false
        queue.sync {
            if let last = lastShownAt[key], now.timeIntervalSince(last) < 5 { shouldShow = false }
            else { lastShownAt[key] = now; shouldShow = true }
        }
        if shouldShow { DispatchQueue.main.async { InfoHUDCenter.success("Synced \(changes) change\(changes == 1 ? "" : "s")") } }
    }
}