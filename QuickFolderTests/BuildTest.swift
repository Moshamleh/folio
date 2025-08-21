import XCTest
@testable import QuickFolder

class BuildTest: XCTestCase {
    
    func testBasicFunctionality() {
        // Test that basic classes can be instantiated
        let appConfig = AppConfig()
        XCTAssertNotNil(appConfig)
        
        let fileMoveService = FileMoveService.shared
        XCTAssertNotNil(fileMoveService)
        
        let fileChangeMonitor = FileChangeMonitor.shared
        XCTAssertNotNil(fileChangeMonitor)
        
        // Test RecentDestination creation
        let bookmark = "test".data(using: .utf8)!
        let destination = RecentDestination(name: "Test", folderBookmark: bookmark, uniqueID: "test-id")
        XCTAssertEqual(destination.name, "Test")
        XCTAssertEqual(destination.uniqueID, "test-id")
        
        // Test MoveDestination enum
        let moveDestination = MoveDestination.recent(destination)
        switch moveDestination {
        case .recent(let dest):
            XCTAssertEqual(dest.name, "Test")
        }
    }
    
    func testAppConfigRecentDestinations() {
        let appConfig = AppConfig()
        let bookmark = "test".data(using: .utf8)!
        
        // Test adding recent destination
        appConfig.addRecentDestination(bookmark: bookmark, name: "Test Folder")
        XCTAssertEqual(appConfig.recentDestinations.count, 1)
        
        // Test fetching sorted destinations
        let sorted = appConfig.fetchRecentDestinationsSorted()
        XCTAssertEqual(sorted.count, 1)
        XCTAssertEqual(sorted[0].name, "Test Folder")
    }
    
    func testFileMoveServiceBasics() {
        let service = FileMoveService.shared
        
        // Test collision check with non-existent directory (should not crash)
        let tempDir = FileManager.default.temporaryDirectory
        let result = service.checkForCollision(fileName: "test.txt", in: tempDir)
        XCTAssertFalse(result) // File doesn't exist, so no collision
        
        // Test unique name generation
        let uniqueName = service.generateUniqueFileName(for: "test.txt", in: tempDir)
        XCTAssertEqual(uniqueName, "test.txt") // No collision, so same name
    }
}