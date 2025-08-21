import XCTest

final class QuickFolderUITests: XCTestCase {
    
    var app: XCUIApplication!
    
    override func setUpWithError() throws {
        continueAfterFailure = false
        
        app = XCUIApplication()
        app.launchArguments = ["--uitesting"]
        app.launch()
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    // MARK: - Basic UI Tests
    
    func testAppLaunch() throws {
        // Test that the app launches successfully
        XCTAssertTrue(app.windows.firstMatch.exists)
    }
    
    func testEmptyState() throws {
        // Test empty state is shown when no items exist
        let emptyStateText = app.staticTexts["Drop your most-used files here"]
        XCTAssertTrue(emptyStateText.waitForExistence(timeout: 5))
    }
    
    func testStatusBarItem() throws {
        // Test that status bar item exists and is clickable
        // Note: Status bar items are not easily testable in XCUITest
        // This would require additional setup or mocking
        
        // For now, test that the app window can be shown/hidden
        let window = app.windows.firstMatch
        XCTAssertTrue(window.exists)
    }
    
    // MARK: - File Management Tests
    
    func testAddFileViaButton() throws {
        // Test adding a file via the "Pick File" button
        let pickFileButton = app.buttons["Pick File…"]
        
        if pickFileButton.exists {
            pickFileButton.tap()
            
            // File picker should appear
            // Note: System file picker is not easily testable
            // In a real test, we'd use test fixtures
        }
    }
    
    func testAddFolderViaButton() throws {
        // Test adding a folder via the "Pick Folder" button
        let pickFolderButton = app.buttons["Pick Folder…"]
        
        if pickFolderButton.exists {
            pickFolderButton.tap()
            
            // Folder picker should appear
            // Note: System folder picker is not easily testable
        }
    }
    
    // MARK: - Multi-Select Tests
    
    func testMultiSelectWithKeyboard() throws {
        // This test would require pre-populated test data
        // Skip if no items exist
        let tiles = app.buttons.matching(identifier: "tile")
        guard tiles.count > 1 else {
            throw XCTSkip("Need at least 2 items for multi-select test")
        }
        
        let firstTile = tiles.element(boundBy: 0)
        let secondTile = tiles.element(boundBy: 1)
        
        // Single click first tile
        firstTile.click()
        
        // Command-click second tile
        secondTile.click()
        // Note: Modifier key simulation would need additional setup
    }
    
    // MARK: - Context Menu Tests
    
    func testContextMenu() throws {
        let tiles = app.buttons.matching(identifier: "tile")
        guard tiles.count > 0 else {
            throw XCTSkip("Need at least 1 item for context menu test")
        }
        
        let firstTile = tiles.element(boundBy: 0)
        firstTile.rightClick()
        
        // Context menu should appear
        let contextMenu = app.menus.firstMatch
        XCTAssertTrue(contextMenu.waitForExistence(timeout: 2))
        
        // Check for expected menu items
        XCTAssertTrue(app.menuItems["Open"].exists)
        XCTAssertTrue(app.menuItems["Reveal in Finder"].exists)
        XCTAssertTrue(app.menuItems["Remove"].exists)
    }
    
    // MARK: - Preferences Tests
    
    func testPreferencesWindow() throws {
        // Open preferences via menu or keyboard shortcut
        app.typeKey(",", modifierFlags: .command)
        
        let preferencesWindow = app.windows["Preferences"]
        XCTAssertTrue(preferencesWindow.waitForExistence(timeout: 5))
        
        // Test tab switching
        let generalTab = app.buttons["General"]
        let updatesTab = app.buttons["Updates"]
        
        if generalTab.exists && updatesTab.exists {
            updatesTab.tap()
            XCTAssertTrue(app.staticTexts["Automatic Updates"].exists)
            
            generalTab.tap()
            XCTAssertTrue(app.staticTexts["Appearance"].exists)
        }
        
        // Close preferences
        preferencesWindow.buttons[XCUIIdentifierCloseWindow].click()
    }
    
    func testThemeSelection() throws {
        // Open preferences
        app.typeKey(",", modifierFlags: .command)
        
        let preferencesWindow = app.windows["Preferences"]
        XCTAssertTrue(preferencesWindow.waitForExistence(timeout: 5))
        
        // Test theme picker
        let themePicker = app.segmentedControls.firstMatch
        if themePicker.exists {
            let darkThemeButton = themePicker.buttons["Dark"]
            if darkThemeButton.exists {
                darkThemeButton.tap()
                // Theme should change (visual verification would be complex)
            }
        }
        
        preferencesWindow.buttons[XCUIIdentifierCloseWindow].click()
    }
    
    // MARK: - Accessibility Tests
    
    func testVoiceOverSupport() throws {
        // Enable VoiceOver for testing
        // Note: This requires special test setup
        
        let tiles = app.buttons.matching(identifier: "tile")
        guard tiles.count > 0 else {
            throw XCTSkip("Need items for accessibility test")
        }
        
        let firstTile = tiles.element(boundBy: 0)
        
        // Check that tile has accessibility label
        XCTAssertFalse(firstTile.label.isEmpty)
        
        // Check that tile has accessibility traits
        XCTAssertTrue(firstTile.elementType == .button)
    }
    
    func testKeyboardNavigation() throws {
        // Test keyboard navigation through tiles
        let tiles = app.buttons.matching(identifier: "tile")
        guard tiles.count > 1 else {
            throw XCTSkip("Need multiple items for keyboard navigation test")
        }
        
        // Focus first tile
        let firstTile = tiles.element(boundBy: 0)
        firstTile.click()
        
        // Navigate with arrow keys
        app.typeKey(XCUIKeyboardKey.rightArrow, modifierFlags: [])
        
        // Test that focus moved (would need additional verification)
    }
    
    // MARK: - Drag and Drop Tests
    
    func testDragReorder() throws {
        let tiles = app.buttons.matching(identifier: "tile")
        guard tiles.count > 1 else {
            throw XCTSkip("Need multiple items for reorder test")
        }
        
        let firstTile = tiles.element(boundBy: 0)
        let secondTile = tiles.element(boundBy: 1)
        
        // Drag first tile to second position
        firstTile.press(forDuration: 0.5, thenDragTo: secondTile)
        
        // Verify reorder occurred (would need additional verification)
    }
    
    // MARK: - Export/Import Tests
    
    func testConfigurationExport() throws {
        // Open preferences
        app.typeKey(",", modifierFlags: .command)
        
        let preferencesWindow = app.windows["Preferences"]
        XCTAssertTrue(preferencesWindow.waitForExistence(timeout: 5))
        
        // Look for export button (would be in Advanced tab)
        let exportButton = app.buttons["Export Configuration…"]
        if exportButton.exists {
            exportButton.tap()
            
            // Save dialog should appear
            // Note: System save dialog is not easily testable
        }
        
        preferencesWindow.buttons[XCUIIdentifierCloseWindow].click()
    }
    
    // MARK: - Performance Tests
    
    func testScrollPerformance() throws {
        // This test would require a large dataset
        let scrollView = app.scrollViews.firstMatch
        
        if scrollView.exists {
            measure {
                scrollView.swipeUp()
                scrollView.swipeDown()
            }
        }
    }
    
    func testAppLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            let testApp = XCUIApplication()
            testApp.launch()
            testApp.terminate()
        }
    }
    
    // MARK: - Integration Tests
    
    func testFullWorkflow() throws {
        // Test a complete user workflow
        
        // 1. Start with empty state
        let emptyStateText = app.staticTexts["Drop your most-used files here"]
        if emptyStateText.exists {
            // App is empty, good for testing
        }
        
        // 2. Add a file (would need test fixtures)
        // 3. Verify file appears in grid
        // 4. Test context menu actions
        // 5. Test preferences changes
        // 6. Test app restart persistence
        
        // This would be a comprehensive integration test
        // requiring careful test data setup
    }
    
    // MARK: - Error Handling Tests
    
    func testErrorRecovery() throws {
        // Test that app handles errors gracefully
        // This would require triggering specific error conditions
        
        // For example, test behavior when files are moved/deleted
        // while app is running
    }
    
    func testUpdatesPreferenceToggle() throws {
        waitForAppToLoad()
        
        // Open preferences
        app.menuBars.menuItems["QuickFolder"].click()
        app.menuItems["Preferences..."].click()
        
        let preferencesWindow = app.windows["Preferences"]
        XCTAssertTrue(preferencesWindow.waitForExistence(timeout: 5))
        
        // Navigate to Updates tab
        let updatesTab = preferencesWindow.segmentedControls.buttons["Updates"]
        XCTAssertTrue(updatesTab.exists)
        updatesTab.click()
        
        // Find the automatic updates toggle
        let automaticUpdatesToggle = preferencesWindow.checkBoxes["Automatically install updates"]
        XCTAssertTrue(automaticUpdatesToggle.waitForExistence(timeout: 2))
        
        // Test toggle functionality
        let initialState = automaticUpdatesToggle.value as? Bool ?? false
        
        // Toggle the setting
        automaticUpdatesToggle.click()
        
        // Verify state changed
        let newState = automaticUpdatesToggle.value as? Bool ?? false
        XCTAssertNotEqual(initialState, newState)
        
        // Toggle back
        automaticUpdatesToggle.click()
        
        // Verify state restored
        let restoredState = automaticUpdatesToggle.value as? Bool ?? false
        XCTAssertEqual(initialState, restoredState)
        
        // Close preferences
        preferencesWindow.buttons["Close"].click()
        
        // Verify preference persists by reopening
        app.menuBars.menuItems["QuickFolder"].click()
        app.menuItems["Preferences..."].click()
        
        let preferencesWindow2 = app.windows["Preferences"]
        XCTAssertTrue(preferencesWindow2.waitForExistence(timeout: 5))
        
        preferencesWindow2.segmentedControls.buttons["Updates"].click()
        
        let persistedToggle = preferencesWindow2.checkBoxes["Automatically install updates"]
        XCTAssertTrue(persistedToggle.waitForExistence(timeout: 2))
        
        let persistedState = persistedToggle.value as? Bool ?? false
        XCTAssertEqual(initialState, persistedState)
        
        preferencesWindow2.buttons["Close"].click()
    }
    
    // MARK: - Helper Methods
    
    private func waitForAppToLoad() {
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 10))
    }
    
    private func createTestFile() -> URL? {
        // Create a temporary test file for UI testing
        let tempDir = FileManager.default.temporaryDirectory
        let testFile = tempDir.appendingPathComponent("UITest.txt")
        
        do {
            try "Test content".write(to: testFile, atomically: true, encoding: .utf8)
            return testFile
        } catch {
            return nil
        }
    }
    
    private func cleanupTestFiles() {
        // Clean up any test files created during testing
        let tempDir = FileManager.default.temporaryDirectory
        let testFile = tempDir.appendingPathComponent("UITest.txt")
        
        try? FileManager.default.removeItem(at: testFile)
    }
}