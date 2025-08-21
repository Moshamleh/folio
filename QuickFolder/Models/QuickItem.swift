import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif
import CoreTransferable
import UniformTypeIdentifiers
import AppKit

// MARK: - Tile Appearance Types

enum TintOption: String, Codable, CaseIterable {
    case none = "none"
    case blue = "blue"
    case purple = "purple"
    case pink = "pink"
    case orange = "orange"
    case yellow = "yellow"
    case green = "green"
    case red = "red"
    case gray = "gray"
    
    var displayName: String {
        switch self {
        case .none: return "None"
        case .blue: return "Blue"
        case .purple: return "Purple"
        case .pink: return "Pink"
        case .orange: return "Orange"
        case .yellow: return "Yellow"
        case .green: return "Green"
        case .red: return "Red"
        case .gray: return "Gray"
        }
    }
    
    var color: NSColor? {
        switch self {
        case .none: return nil
        case .blue: return NSColor.systemBlue
        case .purple: return NSColor.systemPurple
        case .pink: return NSColor.systemPink
        case .orange: return NSColor.systemOrange
        case .yellow: return NSColor.systemYellow
        case .green: return NSColor.systemGreen
        case .red: return NSColor.systemRed
        case .gray: return NSColor.systemGray
        }
    }
}

public enum FinderColorTag: String, CaseIterable {
    case red = "Red", orange = "Orange", yellow = "Yellow",
         green = "Green", blue = "Blue", purple = "Purple", gray = "Gray"
}

extension TintOption {
    var finderTagName: String? {
        switch self {
        case .red: return FinderColorTag.red.rawValue
        case .orange: return FinderColorTag.orange.rawValue
        case .yellow: return FinderColorTag.yellow.rawValue
        case .green: return FinderColorTag.green.rawValue
        case .blue: return FinderColorTag.blue.rawValue
        case .purple: return FinderColorTag.purple.rawValue
        case .gray: return FinderColorTag.gray.rawValue
        case .pink: return nil // no direct Finder color
        case .none: return nil
        }
    }

    static func fromFinderTags(_ tagNames: [String]?) -> TintOption {
        guard let name = tagNames?.first(where: { FinderColorTag(rawValue: $0) != nil }) else { return .none }
        switch name {
        case FinderColorTag.red.rawValue: return .red
        case FinderColorTag.orange.rawValue: return .orange
        case FinderColorTag.yellow.rawValue: return .yellow
        case FinderColorTag.green.rawValue: return .green
        case FinderColorTag.blue.rawValue: return .blue
        case FinderColorTag.purple.rawValue: return .purple
        case FinderColorTag.gray.rawValue: return .gray
        default: return .none
        }
    }
}

enum OverlayPosition: String, Codable, CaseIterable {
    case center = "center"
    case topRight = "topRight"
    
    var displayName: String {
        switch self {
        case .center: return "Center"
        case .topRight: return "Top Right"
        }
    }
}

struct BrandPreset: Identifiable, Codable, Equatable {
    let id: String            // slug (e.g., "youtube")
    let name: String          // "YouTube Red"
    let tintHex: String?      // e.g., "#FF0000" (nil = None)
    let symbolName: String?   // SF Symbols name (e.g., "play.fill")
    let symbolPosition: OverlayPosition // .center or .topRight
    let symbolScale: Double   // 0.25…1.5 (default 0.9)
    let symbolRounded: Bool   // whether to round mask
    
    var tintColor: NSColor? {
        guard let hex = tintHex else { return nil }
        return NSColor(hex: hex)
    }
}

extension BrandPreset {
    static let defaultLibrary: [BrandPreset] = [
        BrandPreset(id: "youtube", name: "YouTube Red", tintHex: "#FF0000", symbolName: "play.fill", symbolPosition: .center, symbolScale: 0.9, symbolRounded: true),
        BrandPreset(id: "figma", name: "Figma Purple", tintHex: "#7C3AED", symbolName: "square.on.square", symbolPosition: .topRight, symbolScale: 0.9, symbolRounded: true),
        BrandPreset(id: "adobe", name: "Adobe Red", tintHex: "#FF2D2D", symbolName: "a.square.fill", symbolPosition: .topRight, symbolScale: 0.9, symbolRounded: false),
        BrandPreset(id: "notion", name: "Notion Mono", tintHex: "#111111", symbolName: "n.square.fill", symbolPosition: .center, symbolScale: 0.9, symbolRounded: false),
        BrandPreset(id: "spotify", name: "Spotify Green", tintHex: "#1DB954", symbolName: "waveform.circle.fill", symbolPosition: .center, symbolScale: 0.95, symbolRounded: true),
        BrandPreset(id: "github", name: "GitHub Dark", tintHex: "#0D1117", symbolName: "chevron.left.slash.chevron.right", symbolPosition: .center, symbolScale: 0.9, symbolRounded: false),
        BrandPreset(id: "xblue", name: "X Blue", tintHex: "#1D9BF0", symbolName: "xmark", symbolPosition: .center, symbolScale: 0.9, symbolRounded: false),
        BrandPreset(id: "apple", name: "Apple Blue", tintHex: "#0A84FF", symbolName: "folder.fill", symbolPosition: .topRight, symbolScale: 0.9, symbolRounded: true)
    ]
}

struct TileAppearance: Codable {
    var tint: TintOption?
    var overlayImageBookmark: Data?
    var overlayPosition: OverlayPosition = .center
    var overlayScale: Double = 1.0 // 0.25...1.5
    var overlayRounded: Bool = false
    
    // Runtime-only UI state (not persisted)
    var appliedPresetID: String?
    
    init(tint: TintOption? = nil, overlayImageBookmark: Data? = nil, overlayPosition: OverlayPosition = .center, overlayScale: Double = 1.0, overlayRounded: Bool = false) {
        self.tint = tint
        self.overlayImageBookmark = overlayImageBookmark
        self.overlayPosition = overlayPosition
        self.overlayScale = max(0.25, min(1.5, overlayScale)) // Clamp to valid range
        self.overlayRounded = overlayRounded
        self.appliedPresetID = nil
    }
    
    // Create from brand preset
    init(from preset: BrandPreset) {
        self.tint = preset.tintColor?.tintOption
        self.overlayImageBookmark = nil // Will be set to SF Symbol data
        self.overlayPosition = preset.symbolPosition
        self.overlayScale = preset.symbolScale
        self.overlayRounded = preset.symbolRounded
        self.appliedPresetID = preset.id
    }
    
    private enum CodingKeys: String, CodingKey {
        case tint, overlayImageBookmark, overlayPosition, overlayScale, overlayRounded
        // appliedPresetID is intentionally excluded from persistence
    }
}

struct QuickItem: Codable, Identifiable, Equatable, Transferable {
    let id: UUID
    var displayName: String
    var customLabel: String?
    var bookmarkData: Data
    var lastResolvedURL: URL?
    var createdAt: Date
    var lastAccessedAt: Date
    var isNewUntil: Date?
    var bookmarkHash: String // For deduplication (legacy)
    var uniqueID: String // Stable file identifier for robust deduplication
    var tileAppearance: TileAppearance?
    
    init(displayName: String, bookmarkData: Data, resolvedURL: URL? = nil, customLabel: String? = nil) {
        self.id = UUID()
        self.displayName = displayName
        self.customLabel = customLabel
        self.bookmarkData = bookmarkData
        self.lastResolvedURL = resolvedURL
        self.createdAt = Date()
        self.lastAccessedAt = Date()
        self.isNewUntil = Date().addingTimeInterval(10 * 60) // 10 minutes
        self.bookmarkHash = Self.generateBookmarkHash(bookmarkData)
        self.uniqueID = Self.generateUniqueID(for: resolvedURL, bookmarkData: bookmarkData)
    }
    
    // For decoding legacy items without bookmarkHash
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        displayName = try container.decode(String.self, forKey: .displayName)
        customLabel = try container.decodeIfPresent(String.self, forKey: .customLabel)
        bookmarkData = try container.decode(Data.self, forKey: .bookmarkData)
        lastResolvedURL = try container.decodeIfPresent(URL.self, forKey: .lastResolvedURL)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        lastAccessedAt = try container.decode(Date.self, forKey: .lastAccessedAt)
        isNewUntil = try container.decodeIfPresent(Date.self, forKey: .isNewUntil)
        
        // Generate hash for legacy items
        if let hash = try container.decodeIfPresent(String.self, forKey: .bookmarkHash) {
            bookmarkHash = hash
        } else {
            bookmarkHash = Self.generateBookmarkHash(bookmarkData)
        }
        
        // Generate uniqueID for legacy items (migration)
        if let uid = try container.decodeIfPresent(String.self, forKey: .uniqueID) {
            uniqueID = uid
        } else {
            uniqueID = Self.generateUniqueID(for: lastResolvedURL, bookmarkData: bookmarkData)
        }
        
        // Handle tileAppearance (optional for backward compatibility)
        tileAppearance = try container.decodeIfPresent(TileAppearance.self, forKey: .tileAppearance)
    }
    
    private enum CodingKeys: String, CodingKey {
        case id, displayName, customLabel, bookmarkData, lastResolvedURL
        case createdAt, lastAccessedAt, isNewUntil, bookmarkHash, uniqueID, tileAppearance
    }
    
    private static func generateBookmarkHash(_ bookmarkData: Data) -> String {
        #if canImport(CryptoKit)
        let hash = SHA256.hash(data: bookmarkData)
        return hash.compactMap { String(format: "%02x", $0) }.joined()
        #else
        return String(bookmarkData.hashValue, radix: 16)
        #endif
    }
    
    static func generateUniqueID(for url: URL?, bookmarkData: Data?) -> String {
        // Try to get file ID first (most stable)
        if let url = url,
           let resourceValues = try? url.resourceValues(forKeys: [.fileResourceIdentifierKey]),
           let fileID = resourceValues.fileResourceIdentifier {
            return "fileid:\(fileID)"
        }
        
        // Fallback to bookmark-based hash for stability
        if let bookmarkData = bookmarkData {
            return "bookmark:\(generateBookmarkHash(bookmarkData))"
        }
        
        // Final fallback to URL path hash
        if let url = url {
            let pathData = url.standardizedFileURL.path.data(using: .utf8) ?? Data()
            #if canImport(CryptoKit)
            let hash = SHA256.hash(data: pathData)
            return "path:\(hash.compactMap { String(format: "%02x", $0) }.joined())"
            #else
            return "path:\(String(pathData.hashValue, radix: 16))"
            #endif
        }
        
        // Should not reach here
        return "unknown:\(UUID().uuidString)"
    }
    
    var isNew: Bool {
        guard let newUntil = isNewUntil else { return false }
        return Date() < newUntil
    }
    
    var effectiveDisplayName: String {
        return customLabel?.isEmpty == false ? customLabel! : displayName
    }
    
    mutating func clearNewBadge() {
        isNewUntil = nil
    }
    
    mutating func updateLastAccessed() {
        lastAccessedAt = Date()
    }
    
    /// Check if this item has a custom Finder icon applied
    var hasCustomFinderIcon: Bool {
        guard let url = lastResolvedURL else { return false }
        
        do {
            let resourceValues = try url.resourceValues(forKeys: [.customIconKey])
            return resourceValues.customIcon != nil
        } catch {
            return false
        }
    }
    
    static func == (lhs: QuickItem, rhs: QuickItem) -> Bool {
        lhs.id == rhs.id
    }
    
    // MARK: - Transferable
    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .quickFolderItem)
    }
}

extension UTType {
    static let quickFolderItem = UTType(exportedAs: "com.grm.quickfolder.item")
}

// MARK: - NSColor Hex Extension

extension NSColor {
    convenience init?(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            return nil
        }
        
        self.init(
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            alpha: Double(a) / 255
        )
    }
    
    var tintOption: TintOption? {
        // Map NSColor to closest TintOption
        let systemBlue = NSColor.systemBlue
        let systemPurple = NSColor.systemPurple
        let systemPink = NSColor.systemPink
        let systemOrange = NSColor.systemOrange
        let systemGreen = NSColor.systemGreen
        
        let colors: [(TintOption, NSColor)] = [
            (.blue, systemBlue),
            (.purple, systemPurple),
            (.pink, systemPink),
            (.orange, systemOrange),
            (.green, systemGreen)
        ]
        
        // Find closest match by color distance
        var closestOption: TintOption?
        var minDistance: Double = Double.greatestFiniteMagnitude
        
        for (option, color) in colors {
            let distance = colorDistance(to: color)
            if distance < minDistance {
                minDistance = distance
                closestOption = option
            }
        }
        
        // If distance is too large, return nil (no match)
        return minDistance < 0.3 ? closestOption : nil
    }
    
    private func colorDistance(to other: NSColor) -> Double {
        guard let selfRGB = self.usingColorSpace(.sRGB),
              let otherRGB = other.usingColorSpace(.sRGB) else {
            return Double.greatestFiniteMagnitude
        }
        
        let dr = selfRGB.redComponent - otherRGB.redComponent
        let dg = selfRGB.greenComponent - otherRGB.greenComponent
        let db = selfRGB.blueComponent - otherRGB.blueComponent
        
        return sqrt(dr*dr + dg*dg + db*db)
    }
}