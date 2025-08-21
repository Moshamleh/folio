import Foundation

struct FeatureFlags {
    #if DEBUG
    static var syncPushEnabled: Bool = false // optional: disable push in Debug until entitlements ready
    #else
    static var syncPushEnabled: Bool = true
    #endif
}