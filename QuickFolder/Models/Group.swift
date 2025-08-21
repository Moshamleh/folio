import Foundation

struct Group: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var items: [QuickItem]
    var createdAt: Date
    var isDefault: Bool
    
    init(name: String, isDefault: Bool = false) {
        self.id = UUID()
        self.name = name
        self.items = []
        self.createdAt = Date()
        self.isDefault = isDefault
    }
    
    // For decoding
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        items = try container.decodeIfPresent([QuickItem].self, forKey: .items) ?? []
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        isDefault = try container.decodeIfPresent(Bool.self, forKey: .isDefault) ?? false
    }
    
    private enum CodingKeys: String, CodingKey {
        case id, name, items, createdAt, isDefault
    }
    
    static func == (lhs: Group, rhs: Group) -> Bool {
        lhs.id == rhs.id
    }
    
    // Default groups factory
    static func createDefaultGroups() -> [Group] {
        return [
            Group(name: "Main", isDefault: true),
            Group(name: "Images", isDefault: true),
            Group(name: "Docs", isDefault: true),
            Group(name: "Screenshots", isDefault: true)
        ]
    }
    
    @discardableResult
    mutating func addItem(_ item: QuickItem) -> Bool {
        // Check for duplicates
        if items.contains(where: { $0.bookmarkHash == item.bookmarkHash }) {
            return false
        }
        items.append(item)
        return true
    }
    
    mutating func removeItem(_ item: QuickItem) {
        items.removeAll { $0.id == item.id }
    }
    
    func isDuplicate(_ item: QuickItem) -> QuickItem? {
        return items.first { $0.bookmarkHash == item.bookmarkHash }
    }
}