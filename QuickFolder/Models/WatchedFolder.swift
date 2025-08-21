import Foundation

struct WatchedFolder: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var folderBookmark: Data
    var isActive: Bool
    var recursive: Bool
    var lastResolvedURL: URL?
    
    init(name: String, folderBookmark: Data, isActive: Bool = true, recursive: Bool = true) {
        self.id = UUID()
        self.name = name
        self.folderBookmark = folderBookmark
        self.isActive = isActive
        self.recursive = recursive
        self.lastResolvedURL = nil
    }
    
    // For decoding legacy items
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        folderBookmark = try container.decode(Data.self, forKey: .folderBookmark)
        isActive = try container.decodeIfPresent(Bool.self, forKey: .isActive) ?? true
        recursive = try container.decodeIfPresent(Bool.self, forKey: .recursive) ?? true
        lastResolvedURL = try container.decodeIfPresent(URL.self, forKey: .lastResolvedURL)
    }
    
    private enum CodingKeys: String, CodingKey {
        case id, name, folderBookmark, isActive, recursive, lastResolvedURL
    }
    
    static func == (lhs: WatchedFolder, rhs: WatchedFolder) -> Bool {
        lhs.id == rhs.id
    }
}