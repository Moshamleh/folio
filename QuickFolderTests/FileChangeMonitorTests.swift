import XCTest
@testable import QuickFolder

class FileChangeMonitorTests: XCTestCase {
    var fileChangeMonitor: FileChangeMonitor!
    var tempDirectory: URL!
    var appConfig: AppConfig!
    
    override func setUp() {
        super.setUp()
        fileChangeMonitor = FileChangeMonitor.shared
        appConfig = AppConfig.shared
        
        // Create temporary directory for testing
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuickFolderTests")
            .appendingPathComponent(UUID().uuidString)
        
        try! FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }
    
    override func tearDown() {
        // Clean up temp directory
        try? FileManager.default.removeItem(at: tempDirectory)
        fileChangeMonitor = nil
        tempDirectory = nil
        super.tearDown()
    }
    
    func testFileChangeMonitorInitialization() {
        // Test that FileChangeMonitor can be initialized
        let monitor = FileChangeMonitor.shared
        XCTAssertNotNil(monitor)
    }
    
    func testForceRefresh() {
        // Create a test file
        let testFile = tempDirectory.appendingPathComponent("test.txt")
        try! "test content".write(to: testFile, atomically: true, encoding: .utf8)
        
        // Create bookmark and QuickItem
        guard let bookmark = BookmarkStore.shared.createBookmark(for: testFile) else {
            XCTFail("Failed to create bookmark")
            return
        }
        
        let item = QuickItem(
            displayName: "test.txt",
            bookmarkData: bookmark,
            resolvedURL: testFile
        )
        
        // Add to app config
        let originalCount = appConfig.items.count
        _ = appConfig.addItem(item)
        
        // Force refresh should not crash
        fileChangeMonitor.forceRefresh()
        
        // Clean up
        appConfig.removeItem(item)
        XCTAssertEqual(appConfig.items.count, originalCount)
    }
    
    func testQuickItemMissingProperty() {
        // Create a test file
        let testFile = tempDirectory.appendingPathComponent("test.txt")
        try! "test content".write(to: testFile, atomically: true, encoding: .utf8)
        
        // Create bookmark and QuickItem
        guard let bookmark = BookmarkStore.shared.createBookmark(for: testFile) else {
            XCTFail("Failed to create bookmark")
            return
        }
        
        let item = QuickItem(
            displayName: "test.txt",
            bookmarkData: bookmark,
            resolvedURL: testFile
        )
        
        // File exists, should not be missing
        XCTAssertFalse(item.isMissing)
        
        // Delete the file
        try! FileManager.default.removeItem(at: testFile)
        
        // Now it should be missing
        XCTAssertTrue(item.isMissing)
    }
    
    func testCurrentResolvedURL() {
        // Create a test file
        let testFile = tempDirectory.appendingPathComponent("test.txt")
        try! "test content".write(to: testFile, atomically: true, encoding: .utf8)
        
        // Create bookmark and QuickItem
        guard let bookmark = BookmarkStore.shared.createBookmark(for: testFile) else {
            XCTFail("Failed to create bookmark")
            return
        }
        
        var item = QuickItem(
            displayName: "test.txt",
            bookmarkData: bookmark,
            resolvedURL: testFile
        )
        
        // Should resolve to the test file
        XCTAssertEqual(item.currentResolvedURL, testFile)
        
        // Clear cached URL
        item.lastResolvedURL = nil
        
        // Should still resolve via bookmark
        XCTAssertEqual(item.currentResolvedURL, testFile)
        
        // Delete file
        try! FileManager.default.removeItem(at: testFile)
        
        // Should return nil
        XCTAssertNil(item.currentResolvedURL)
    }
    
    func testRefreshSpecificItems() {
        // Create test files
        let testFile1 = tempDirectory.appendingPathComponent("test1.txt")
        let testFile2 = tempDirectory.appendingPathComponent("test2.txt")
        
        try! "content1".write(to: testFile1, atomically: true, encoding: .utf8)
        try! "content2".write(to: testFile2, atomically: true, encoding: .utf8)
        
        // Create bookmarks and QuickItems
        guard let bookmark1 = BookmarkStore.shared.createBookmark(for: testFile1),
              let bookmark2 = BookmarkStore.shared.createBookmark(for: testFile2) else {
            XCTFail("Failed to create bookmarks")
            return
        }
        
        let item1 = QuickItem(displayName: "test1.txt", bookmarkData: bookmark1, resolvedURL: testFile1)
        let item2 = QuickItem(displayName: "test2.txt", bookmarkData: bookmark2, resolvedURL: testFile2)
        
        // Add to app config
        let originalCount = appConfig.items.count
        _ = appConfig.addItem(item1)
        _ = appConfig.addItem(item2)
        
        // Refresh specific items should not crash
        fileChangeMonitor.refreshItems([item1, item2])
        
        // Clean up
        appConfig.removeItem(item1)
        appConfig.removeItem(item2)
        XCTAssertEqual(appConfig.items.count, originalCount)
    }
    
    func testFileRename() {
        // Create a test file
        let originalFile = tempDirectory.appendingPathComponent("original.txt")
        let renamedFile = tempDirectory.appendingPathComponent("renamed.txt")
        
        try! "test content".write(to: originalFile, atomically: true, encoding: .utf8)
        
        // Create bookmark and QuickItem
        guard let bookmark = BookmarkStore.shared.createBookmark(for: originalFile) else {
            XCTFail("Failed to create bookmark")
            return
        }
        
        var item = QuickItem(
            displayName: "original.txt",
            bookmarkData: bookmark,
            resolvedURL: originalFile
        )
        
        // Rename the file
        try! FileManager.default.moveItem(at: originalFile, to: renamedFile)
        
        // The bookmark should still resolve (macOS bookmarks handle renames)
        if let resolvedURL = BookmarkStore.shared.resolveBookmark(bookmark) {
            // Update the item as the monitor would
            item.lastResolvedURL = resolvedURL
            item.displayName = resolvedURL.lastPathComponent
            
            XCTAssertEqual(item.displayName, "renamed.txt")
            XCTAssertEqual(item.lastResolvedURL, renamedFile)
        }
    }
    
    func testPeriodicRefreshDoesNotCrash() {
        // This test ensures the periodic refresh mechanism doesn't crash
        // We can't easily test the timer behavior in unit tests, but we can test
        // that the refresh methods handle edge cases properly
        
        // Test with empty items
        fileChangeMonitor.forceRefresh()
        
        // Test with invalid bookmarks
        let invalidBookmark = "invalid-bookmark-data".data(using: .utf8)!
        let invalidItem = QuickItem(
            displayName: "invalid.txt",
            bookmarkData: invalidBookmark,
            resolvedURL: nil
        )
        
        let originalCount = appConfig.items.count
        _ = appConfig.addItem(invalidItem)
        
        // Should handle invalid bookmarks gracefully
        fileChangeMonitor.forceRefresh()
        
        // Clean up
        appConfig.removeItem(invalidItem)
        XCTAssertEqual(appConfig.items.count, originalCount)
    }
}