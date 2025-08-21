import AppKit
import ServiceManagement

final class LaunchAtLoginService {
    static let shared = LaunchAtLoginService()

    @discardableResult
    func setEnabled(_ enabled: Bool) -> Bool {
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
                return true
            } catch {
                AppLog.error("LaunchAtLogin toggle failed: \(error)")
                return false
            }
        } else {
            AppLog.info("LaunchAtLogin not supported on this macOS version")
            return false
        }
    }
}