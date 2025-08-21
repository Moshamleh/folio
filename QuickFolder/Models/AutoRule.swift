import Foundation
import UniformTypeIdentifiers

struct AutoRule: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var enabled: Bool
    var matchType: MatchType
    var targetGroupID: UUID
    var alsoMove: Bool
    var moveDestinationBookmark: Data?
    var lastResolvedMoveURL: URL?
    
    enum MatchType: Codable, Equatable {
        case utType(String) // UTType identifier
        case namePrefix(String)
        case screenshot // Special case for screenshots
        
        var displayName: String {
            switch self {
            case .utType(let identifier):
                if let utType = UTType(identifier) {
                    return utType.localizedDescription ?? identifier
                }
                return identifier
            case .namePrefix(let prefix):
                return "Name starts with '\(prefix)'"
            case .screenshot:
                return "Screenshots"
            }
        }
        
        func matches(url: URL, utType: UTType?) -> Bool {
            switch self {
            case .utType(let identifier):
                guard let fileUTType = utType else { return false }
                let targetUTType = UTType(identifier) ?? UTType.data
                return fileUTType.conforms(to: targetUTType)
                
            case .namePrefix(let prefix):
                return url.lastPathComponent.hasPrefix(prefix)
                
            case .screenshot:
                let filename = url.lastPathComponent
                // Check for common screenshot patterns
                if filename.hasPrefix("Screen Shot") || 
                   filename.hasPrefix("Screenshot") ||
                   filename.contains("Screen Shot") {
                    return true
                }
                // Check UTType if available
                if let fileUTType = utType,
                   let screenshotType = UTType("public.screenshot") {
                    return fileUTType.conforms(to: screenshotType)
                }
                return false
            }
        }
    }
    
    init(name: String, matchType: MatchType, targetGroupID: UUID, enabled: Bool = true, alsoMove: Bool = false, moveDestinationBookmark: Data? = nil) {
        self.id = UUID()
        self.name = name
        self.enabled = enabled
        self.matchType = matchType
        self.targetGroupID = targetGroupID
        self.alsoMove = alsoMove
        self.moveDestinationBookmark = moveDestinationBookmark
        self.lastResolvedMoveURL = nil
    }
    
    // For decoding
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        matchType = try container.decode(MatchType.self, forKey: .matchType)
        targetGroupID = try container.decode(UUID.self, forKey: .targetGroupID)
        alsoMove = try container.decodeIfPresent(Bool.self, forKey: .alsoMove) ?? false
        moveDestinationBookmark = try container.decodeIfPresent(Data.self, forKey: .moveDestinationBookmark)
        lastResolvedMoveURL = try container.decodeIfPresent(URL.self, forKey: .lastResolvedMoveURL)
    }
    
    private enum CodingKeys: String, CodingKey {
        case id, name, enabled, matchType, targetGroupID, alsoMove, moveDestinationBookmark, lastResolvedMoveURL
    }
    
    static func == (lhs: AutoRule, rhs: AutoRule) -> Bool {
        lhs.id == rhs.id
    }
    
    // Default rules factory
    static func createDefaultRules(imagesGroupID: UUID, docsGroupID: UUID, screenshotsGroupID: UUID) -> [AutoRule] {
        return [
            AutoRule(
                name: "Screenshots",
                matchType: .screenshot,
                targetGroupID: screenshotsGroupID,
                enabled: true
            ),
            AutoRule(
                name: "Images",
                matchType: .utType(UTType.image.identifier),
                targetGroupID: imagesGroupID,
                enabled: true
            ),
            AutoRule(
                name: "PDFs",
                matchType: .utType(UTType.pdf.identifier),
                targetGroupID: docsGroupID,
                enabled: true
            )
        ]
    }
}