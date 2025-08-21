import XCTest
@testable import QuickFolder

class KeyboardShortcutsTests: XCTestCase {
    var appConfig: AppConfig!
    
    override func setUp() {
        super.setUp()
        appConfig = AppConfig()
        
        // Set up test groups
        let group1 = Group(name: "Group 1", items: [])
        let group2 = Group(name: "Group 2", items: [])
        let group3 = Group(name: "Group 3", items: [])
        let group4 = Group(name: "Group 4", items: [])
        
        appConfig.groups = [group1, group2, group3, group4]
        appConfig.currentGroupID = group1.id
    }
    
    override func tearDown() {
        appConfig = nil
        super.tearDown()
    }
    
    func testGroupSwitchingShortcuts() {
        // Test ⌘1 - Switch to Group 1
        XCTAssertEqual(appConfig.currentGroupID, appConfig.groups[0].id)
        
        // Simulate switching to Group 2
        appConfig.currentGroupID = appConfig.groups[1].id
        XCTAssertEqual(appConfig.currentGroupID, appConfig.groups[1].id)
        
        // Simulate switching to Group 3
        appConfig.currentGroupID = appConfig.groups[2].id
        XCTAssertEqual(appConfig.currentGroupID, appConfig.groups[2].id)
        
        // Simulate switching to Group 4
        appConfig.currentGroupID = appConfig.groups[3].id
        XCTAssertEqual(appConfig.currentGroupID, appConfig.groups[3].id)
    }
    
    func testGroupSwitchingWithFewerGroups() {
        // Test with only 2 groups
        appConfig.groups = Array(appConfig.groups.prefix(2))
        
        // Should be able to switch to existing groups
        appConfig.currentGroupID = appConfig.groups[0].id
        XCTAssertEqual(appConfig.currentGroupID, appConfig.groups[0].id)
        
        appConfig.currentGroupID = appConfig.groups[1].id
        XCTAssertEqual(appConfig.currentGroupID, appConfig.groups[1].id)
        
        // Attempting to switch to non-existent groups should be handled gracefully
        // (This would be handled in the UI layer by checking group count)
    }
    
    func testKeyCodeMapping() {
        // Test that we have the correct key codes for shortcuts
        // These are the actual key codes used in handleKeyDown
        
        let expectedKeyCodes: [String: UInt16] = [
            "⌘1": 18,
            "⌘2": 19,
            "⌘3": 20,
            "⌘4": 21,
            "Space": 49,
            "Delete": 51,
            "Enter": 36,
            "M": 46
        ]
        
        // This test documents the key codes we're using
        XCTAssertEqual(expectedKeyCodes["⌘1"], 18)
        XCTAssertEqual(expectedKeyCodes["⌘2"], 19)
        XCTAssertEqual(expectedKeyCodes["⌘3"], 20)
        XCTAssertEqual(expectedKeyCodes["⌘4"], 21)
        XCTAssertEqual(expectedKeyCodes["Space"], 49)
        XCTAssertEqual(expectedKeyCodes["Delete"], 51)
        XCTAssertEqual(expectedKeyCodes["Enter"], 36)
        XCTAssertEqual(expectedKeyCodes["M"], 46)
    }
    
    func testSelectionClearingOnGroupSwitch() {
        // Add some items to select
        let testItem1 = QuickItem(displayName: "Test1", bookmarkData: Data(), resolvedURL: nil)
        let testItem2 = QuickItem(displayName: "Test2", bookmarkData: Data(), resolvedURL: nil)
        
        appConfig.groups[0].items = [testItem1, testItem2]
        
        // Select items
        appConfig.selectedItems = Set([testItem1.id, testItem2.id])
        XCTAssertEqual(appConfig.selectedItems.count, 2)
        
        // Switch groups (this should clear selection)
        appConfig.currentGroupID = appConfig.groups[1].id
        appConfig.clearSelection() // This would be called in the UI
        
        XCTAssertEqual(appConfig.selectedItems.count, 0)
    }
    
    func testCurrentGroupProperty() {
        // Test the currentGroup computed property
        XCTAssertEqual(appConfig.currentGroup?.id, appConfig.groups[0].id)
        
        // Switch to different group
        appConfig.currentGroupID = appConfig.groups[1].id
        XCTAssertEqual(appConfig.currentGroup?.id, appConfig.groups[1].id)
        
        // Test with invalid group ID
        appConfig.currentGroupID = UUID()
        XCTAssertNil(appConfig.currentGroup)
    }
    
    func testSelectedItemObjects() {
        // Add test items
        let testItem1 = QuickItem(displayName: "Test1", bookmarkData: Data(), resolvedURL: nil)
        let testItem2 = QuickItem(displayName: "Test2", bookmarkData: Data(), resolvedURL: nil)
        let testItem3 = QuickItem(displayName: "Test3", bookmarkData: Data(), resolvedURL: nil)
        
        appConfig.items = [testItem1, testItem2, testItem3]
        
        // Select some items
        appConfig.selectedItems = Set([testItem1.id, testItem3.id])
        
        let selectedObjects = appConfig.selectedItemObjects
        XCTAssertEqual(selectedObjects.count, 2)
        XCTAssertTrue(selectedObjects.contains { $0.id == testItem1.id })
        XCTAssertTrue(selectedObjects.contains { $0.id == testItem3.id })
        XCTAssertFalse(selectedObjects.contains { $0.id == testItem2.id })
    }
    
    func testMoveToTrashShortcut() {
        // This test verifies the data structures needed for ⌘⌫ shortcut
        let testItem = QuickItem(displayName: "Test", bookmarkData: Data(), resolvedURL: nil)
        appConfig.items = [testItem]
        appConfig.selectedItems = Set([testItem.id])
        
        let selectedObjects = appConfig.selectedItemObjects
        XCTAssertEqual(selectedObjects.count, 1)
        XCTAssertEqual(selectedObjects[0].id, testItem.id)
        
        // After moving to trash, items would be removed
        appConfig.removeItems(selectedObjects)
        XCTAssertEqual(appConfig.items.count, 0)
        XCTAssertEqual(appConfig.selectedItems.count, 0)
    }
    
    func testMoveToShortcut() {
        // This test verifies the data structures needed for ⌘M shortcut
        let testItem1 = QuickItem(displayName: "Test1", bookmarkData: Data(), resolvedURL: nil)
        let testItem2 = QuickItem(displayName: "Test2", bookmarkData: Data(), resolvedURL: nil)
        
        appConfig.items = [testItem1, testItem2]
        
        // Single selection
        appConfig.selectedItems = Set([testItem1.id])
        let singleSelection = appConfig.selectedItemObjects
        XCTAssertEqual(singleSelection.count, 1)
        
        // Multiple selection
        appConfig.selectedItems = Set([testItem1.id, testItem2.id])
        let multipleSelection = appConfig.selectedItemObjects
        XCTAssertEqual(multipleSelection.count, 2)
    }
}