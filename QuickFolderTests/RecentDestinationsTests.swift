import XCTest
@testable import QuickFolder

class RecentDestinationsTests: XCTestCase {
    var appConfig: AppConfig!
    
    override func setUp() {
        super.setUp()
        appConfig = AppConfig()
        appConfig.recentDestinations = [] // Start with empty list
    }
    
    override func tearDown() {
        appConfig = nil
        super.tearDown()
    }
    
    func testAddRecentDestination() {
        // Create mock bookmark data
        let bookmarkData = "mock-bookmark-data".data(using: .utf8)!
        
        // Add first destination
        appConfig.addRecentDestination(bookmark: bookmarkData, name: "Documents")
        
        XCTAssertEqual(appConfig.recentDestinations.count, 1)
        XCTAssertEqual(appConfig.recentDestinations[0].name, "Documents")
    }
    
    func testRecentDestinationsDeDuplication() {
        let bookmarkData1 = "bookmark1".data(using: .utf8)!
        let bookmarkData2 = "bookmark2".data(using: .utf8)!
        
        // Add same destination twice (simulate same uniqueID)
        appConfig.addRecentDestination(bookmark: bookmarkData1, name: "Documents")
        appConfig.addRecentDestination(bookmark: bookmarkData1, name: "Documents Updated")
        
        // Should only have one entry (the updated one)
        XCTAssertEqual(appConfig.recentDestinations.count, 1)
        XCTAssertEqual(appConfig.recentDestinations[0].name, "Documents Updated")
        
        // Add different destination
        appConfig.addRecentDestination(bookmark: bookmarkData2, name: "Downloads")
        XCTAssertEqual(appConfig.recentDestinations.count, 2)
    }
    
    func testRecentDestinationsCapLimit() {
        // Add 8 destinations (more than the 6 limit)
        for i in 1...8 {
            let bookmarkData = "bookmark\(i)".data(using: .utf8)!
            appConfig.addRecentDestination(bookmark: bookmarkData, name: "Folder \(i)")
        }
        
        // Should cap at 6
        XCTAssertEqual(appConfig.recentDestinations.count, 6)
        
        // Should keep the most recent ones (3-8)
        XCTAssertEqual(appConfig.recentDestinations[0].name, "Folder 8")
        XCTAssertEqual(appConfig.recentDestinations[5].name, "Folder 3")
    }
    
    func testUpdateRecentDestinationUsage() {
        // Add multiple destinations
        for i in 1...3 {
            let bookmarkData = "bookmark\(i)".data(using: .utf8)!
            appConfig.addRecentDestination(bookmark: bookmarkData, name: "Folder \(i)")
        }
        
        // Get the uniqueID of the last added item (should be first in list)
        let lastAddedUniqueID = appConfig.recentDestinations[2].uniqueID
        
        // Update usage of the last item
        appConfig.updateRecentDestinationUsage(uniqueID: lastAddedUniqueID)
        
        // It should now be first in the list
        XCTAssertEqual(appConfig.recentDestinations[0].uniqueID, lastAddedUniqueID)
        XCTAssertEqual(appConfig.recentDestinations[0].name, "Folder 1")
    }
    
    func testFetchRecentDestinationsSorted() {
        // Add destinations with different timestamps
        let bookmarkData1 = "bookmark1".data(using: .utf8)!
        let bookmarkData2 = "bookmark2".data(using: .utf8)!
        
        appConfig.addRecentDestination(bookmark: bookmarkData1, name: "Older")
        
        // Simulate time passing
        Thread.sleep(forTimeInterval: 0.01)
        
        appConfig.addRecentDestination(bookmark: bookmarkData2, name: "Newer")
        
        let sorted = appConfig.fetchRecentDestinationsSorted()
        
        XCTAssertEqual(sorted.count, 2)
        XCTAssertEqual(sorted[0].name, "Newer")
        XCTAssertEqual(sorted[1].name, "Older")
        XCTAssertTrue(sorted[0].lastUsedAt > sorted[1].lastUsedAt)
    }
    
    func testRecentDestinationPersistence() throws {
        let bookmarkData = "test-bookmark".data(using: .utf8)!
        appConfig.addRecentDestination(bookmark: bookmarkData, name: "Test Folder")
        
        // Encode
        let encoder = JSONEncoder()
        let data = try encoder.encode(appConfig)
        
        // Decode
        let decoder = JSONDecoder()
        let decodedConfig = try decoder.decode(AppConfig.self, from: data)
        
        XCTAssertEqual(decodedConfig.recentDestinations.count, 1)
        XCTAssertEqual(decodedConfig.recentDestinations[0].name, "Test Folder")
        XCTAssertEqual(decodedConfig.recentDestinations[0].folderBookmark, bookmarkData)
    }
    
    func testRecentDestinationModel() {
        let bookmarkData = "test-bookmark".data(using: .utf8)!
        let destination = RecentDestination(
            name: "Test Folder",
            folderBookmark: bookmarkData,
            uniqueID: "test-unique-id"
        )
        
        XCTAssertNotNil(destination.id)
        XCTAssertEqual(destination.name, "Test Folder")
        XCTAssertEqual(destination.folderBookmark, bookmarkData)
        XCTAssertEqual(destination.uniqueID, "test-unique-id")
        XCTAssertTrue(destination.lastUsedAt.timeIntervalSinceNow > -1) // Recent timestamp
    }
}