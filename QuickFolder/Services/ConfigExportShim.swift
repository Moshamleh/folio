import Foundation
import AppKit

// Temporary shim to satisfy references when ConfigExport.swift is not in target membership.
// Remove this file once Services/ConfigExport.swift is added to the target.

struct ConfigExport: Codable {
    struct Prefs: Codable {
        let theme: AppTheme
        let sizePreset: SizePreset
        let pinned: Bool
        let launchAtLogin: Bool
        let gridDensity: AppConfig.GridDensity
        let gridSpacingValue: Double
    }
    struct PortableItem: Codable, Identifiable, Hashable {
        let id: UUID
        let groupID: UUID?
        let path: String
        let displayName: String
        let kind: String // "file" | "folder"
        let fileID: String?
        let label: String?
    }
    struct PortableGroup: Codable, Identifiable {
        let id: UUID
        let name: String
        let items: [PortableItem]
    }
    struct PortableRecent: Codable, Identifiable {
        let id: UUID
        let path: String
        let displayName: String
        let kind: String // "file" | "folder"
        let lastOpenedAt: Date
    }
    let version: String
    let exportDate: Date
    let prefs: Prefs
    let groups: [PortableGroup]
    let pinnedShortcuts: [PortableItem]
    let recents: [PortableRecent]
}

// Minimal extensions used by ConfigurationManager
extension ConfigExport.PortableItem {
    static func fromQuickItem(_ item: QuickItem, groupID: UUID?) -> ConfigExport.PortableItem? {
        guard let url = item.lastResolvedURL ?? BookmarkStore.shared.resolveBookmark(item.bookmarkData) else { return nil }
        let isFolder = url.hasDirectoryPath
        let fileID: String? = {
            if let rv = try? url.resourceValues(forKeys: [.fileResourceIdentifierKey]), let fid = rv.fileResourceIdentifier {
                return "fileid:\(fid)"
            }
            return nil
        }()
        return ConfigExport.PortableItem(
            id: item.id,
            groupID: groupID,
            path: url.path,
            displayName: item.displayName,
            kind: isFolder ? "folder" : "file",
            fileID: fileID,
            label: item.customLabel
        )
    }
}

extension ConfigExport.PortableRecent {
    static func fromRecent(_ r: RecentEntry) -> ConfigExport.PortableRecent? {
        guard let url = withSecurityScope(bookmark: r.bookmarkData, operation: { $0 }) else { return nil }
        return ConfigExport.PortableRecent(
            id: r.id,
            path: url.path,
            displayName: r.displayName,
            kind: url.hasDirectoryPath ? "folder" : "file",
            lastOpenedAt: r.lastOpenedAt
        )
    }
}