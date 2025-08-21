import Foundation

// Smart visibility heuristics for showing "Relocate (ZSRP)".
// NOTE: This duplicates a subset of BookmarkHealthMonitor logic with quick checks for UI gating.
final class PinHealthService {
    static let shared = PinHealthService()
    private let fm = FileManager.default
    private init() {}

    func needsRelocation(url: URL?) -> Bool {
        guard let url = url else { return true }
        // 1) Reachability
        if (try? url.checkResourceIsReachable()) == false { return true }
        // 2) iCloud placeholder not downloaded
        if let v = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
           v.isUbiquitousItem == true,
           v.ubiquitousItemDownloadingStatus == URLUbiquitousItemDownloadingStatus.notDownloaded { return true }
        return false
    }
}