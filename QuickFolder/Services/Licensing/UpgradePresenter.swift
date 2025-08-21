import Foundation

enum UpgradePresenter {
    static func present() {
        NotificationCenter.default.post(name: Notification.Name("QF_ShowUpgradeModal"), object: nil)
    }
}