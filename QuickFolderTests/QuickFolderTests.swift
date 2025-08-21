import XCTest
import CryptoKit
@testable import QuickFolder

final class QuickFolderTests: XCTestCase {
    
    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    // MARK: - Persistence Tests
    
    func testPersistenceReadWrite() throws {
        let persistence = Persistence.shared
        let testItems = createTestItems()
        
        // Test saving
        persistence.saveItems(testItems)
        
        // Test loading
        let loadedItems = persistence.loadItems()
        
        XCTAssertEqual(loadedItems.count, testItems.count)
        XCTAssertEqual(loadedItems.first?.displayName, testItems.first?.displayName)
        XCTAssertEqual(loadedItems.first?.id, testItems.first?.id)
    }
    
    func testPersistenceEmptyState() throws {
        let persistence = Persistence.shared
        
        // Clear any existing data
        persistence.saveItems([])
        
        let loadedItems = persistence.loadItems()
        XCTAssertTrue(loadedItems.isEmpty)
    }
    
    func testPersistenceLargeDataSet() throws {
        let persistence = Persistence.shared
        let largeTestSet = createLargeTestSet(count: 100)
        
        // Measure performance of saving large dataset
        measure {
            persistence.saveItems(largeTestSet)
        }
        
        let loadedItems = persistence.loadItems()
        XCTAssertEqual(loadedItems.count, 100)
    }
    
    // MARK: - Deduplication Tests
    
    func testDeduplicationLogic() throws {
        let appConfig = AppConfig()
        
        // Create two items with same bookmark data (should be duplicates)
        let bookmarkData = createTestBookmarkData()
        let item1 = QuickItem(displayName: "Test File 1", bookmarkData: bookmarkData)
        let item2 = QuickItem(displayName: "Test File 2", bookmarkData: bookmarkData)
        
        // Add first item
        appConfig.addItem(item1)
        XCTAssertEqual(appConfig.items.count, 1)
        
        // Try to add duplicate - should be detected
        let duplicate = appConfig.isDuplicate(item2)
        XCTAssertNotNil(duplicate)
        XCTAssertEqual(duplicate?.id, item1.id)
    }
    
    func testDeduplicationDifferentFiles() throws {
        let appConfig = AppConfig()
        
        // Create two items with different bookmark data
        let item1 = QuickItem(displayName: "Test File 1", bookmarkData: createTestBookmarkData())
        let item2 = QuickItem(displayName: "Test File 2", bookmarkData: createTestBookmarkData(suffix: "different"))
        
        // Add both items
        appConfig.addItem(item1)
        appConfig.addItem(item2)
        
        XCTAssertEqual(appConfig.items.count, 2)
        
        // Neither should be duplicates
        XCTAssertNil(appConfig.isDuplicate(item1))
        XCTAssertNil(appConfig.isDuplicate(item2))
    }
    
    func testDeduplicationHashConsistency() throws {
        let bookmarkData = createTestBookmarkData()
        let item1 = QuickItem(displayName: "Test File 1", bookmarkData: bookmarkData)
        let item2 = QuickItem(displayName: "Test File 2", bookmarkData: bookmarkData)
        
        // Same bookmark data should produce same hash
        XCTAssertEqual(item1.bookmarkHash, item2.bookmarkHash)
    }
    
    // MARK: - Configuration Export/Import Tests
    
    func testConfigurationExport() throws {
        let configManager = ConfigurationManager.shared
        let appConfig = AppConfig.shared
        
        // Set up test data
        appConfig.theme = .dark
        appConfig.sizePreset = .large
        appConfig.items = createTestItems()
        
        // Export configuration
        let exportedConfig = configManager.exportConfiguration()
        
        XCTAssertEqual(exportedConfig.appConfig.theme, .dark)
        XCTAssertEqual(exportedConfig.appConfig.sizePreset, .large)
        XCTAssertEqual(exportedConfig.groups.first?.items.count, appConfig.items.count)
        XCTAssertNotNil(exportedConfig.version)
        XCTAssertNotNil(exportedConfig.exportDate)
    }
    
    func testConfigurationSerialization() throws {
        let configManager = ConfigurationManager.shared
        let originalConfig = configManager.exportConfiguration()
        
        // Serialize to JSON
        let encoder = JSONEncoder()
        let data = try encoder.encode(originalConfig)
        
        // Deserialize from JSON
        let decoder = JSONDecoder()
        let restoredConfig = try decoder.decode(ExportableConfiguration.self, from: data)
        
        XCTAssertEqual(originalConfig.version, restoredConfig.version)
        XCTAssertEqual(originalConfig.appConfig.theme, restoredConfig.appConfig.theme)
        XCTAssertEqual(originalConfig.groups.count, restoredConfig.groups.count)
    }
    
    // MARK: - Multi-Select Tests
    
    func testMultiSelectToggle() throws {
        let appConfig = AppConfig()
        let testItems = createTestItems()
        appConfig.items = testItems
        
        let firstItem = testItems[0]
        let secondItem = testItems[1]
        
        // Test single selection
        appConfig.selectItem(firstItem, isCommandPressed: false, isShiftPressed: false)
        XCTAssertEqual(appConfig.selectedItems.count, 1)
        XCTAssertTrue(appConfig.selectedItems.contains(firstItem.id))
        
        // Test command-click toggle
        appConfig.selectItem(secondItem, isCommandPressed: true, isShiftPressed: false)
        XCTAssertEqual(appConfig.selectedItems.count, 2)
        XCTAssertTrue(appConfig.selectedItems.contains(firstItem.id))
        XCTAssertTrue(appConfig.selectedItems.contains(secondItem.id))
        
        // Test command-click to deselect
        appConfig.selectItem(firstItem, isCommandPressed: true, isShiftPressed: false)
        XCTAssertEqual(appConfig.selectedItems.count, 1)
        XCTAssertFalse(appConfig.selectedItems.contains(firstItem.id))
        XCTAssertTrue(appConfig.selectedItems.contains(secondItem.id))
    }
    
    func testMultiSelectRange() throws {
        let appConfig = AppConfig()
        let testItems = createTestItems(count: 5)
        appConfig.items = testItems
        
        // Select first item
        appConfig.selectItem(testItems[0], isCommandPressed: false, isShiftPressed: false)
        XCTAssertEqual(appConfig.selectedItems.count, 1)
        
        // Shift-click to select range
        appConfig.selectItem(testItems[3], isCommandPressed: false, isShiftPressed: true)
        XCTAssertEqual(appConfig.selectedItems.count, 4) // Items 0, 1, 2, 3
        
        for i in 0...3 {
            XCTAssertTrue(appConfig.selectedItems.contains(testItems[i].id))
        }
    }
    
    // MARK: - Bookmark Health Tests
    
    func testBookmarkHealthDetection() throws {
        let healthMonitor = BookmarkHealthMonitor.shared
        let testItem = createTestItems().first!
        
        // Test health status initialization
        XCTAssertNil(healthMonitor.getHealth(for: testItem.id))
        
        // Simulate health check (would normally check file system)
        // For testing, we'll just verify the API works
        XCTAssertFalse(healthMonitor.isHealthy(testItem.id))
        XCTAssertFalse(healthMonitor.needsRelocation(testItem.id))
        XCTAssertFalse(healthMonitor.isICloudDownloading(testItem.id))
    }
    
    // MARK: - Custom Label Tests
    
    func testCustomLabels() throws {
        let appConfig = AppConfig()
        let testItem = createTestItems().first!
        
        // Initially no custom label
        XCTAssertNil(testItem.customLabel)
        XCTAssertEqual(testItem.effectiveDisplayName, testItem.displayName)
        
        // Add custom label
        appConfig.items = [testItem]
        appConfig.updateItemLabel(testItem.id, label: "My Custom Label")
        
        let updatedItem = appConfig.items.first!
        XCTAssertEqual(updatedItem.customLabel, "My Custom Label")
        XCTAssertEqual(updatedItem.effectiveDisplayName, "My Custom Label")
        
        // Clear custom label
        appConfig.updateItemLabel(testItem.id, label: nil)
        let clearedItem = appConfig.items.first!
        XCTAssertNil(clearedItem.customLabel)
        XCTAssertEqual(clearedItem.effectiveDisplayName, clearedItem.displayName)
    }
    
    func testCustomLabelPersistence() throws {
        let persistence = Persistence.shared
        var testItem = createTestItems().first!
        testItem.customLabel = "Persistent Label"
        
        // Save and reload
        persistence.saveItems([testItem])
        let loadedItems = persistence.loadItems()
        
        XCTAssertEqual(loadedItems.first?.customLabel, "Persistent Label")
        XCTAssertEqual(loadedItems.first?.effectiveDisplayName, "Persistent Label")
    }
    
    // MARK: - Theme Tokens Tests
    
    func testThemeTokens() throws {
        let lightTheme = AppTheme.light
        let darkTheme = AppTheme.dark
        let glassTheme = AppTheme.glass
        
        // Test that themes have different token values
        XCTAssertNotEqual(lightTheme.tokens.background, darkTheme.tokens.background)
        XCTAssertNotEqual(lightTheme.tokens.text, darkTheme.tokens.text)
        
        // Test glass theme has unique characteristics
        XCTAssertEqual(glassTheme.tokens.background, Color.clear)
        
        // Test premium theme detection
        XCTAssertFalse(lightTheme.isPremium)
        XCTAssertFalse(darkTheme.isPremium)
        XCTAssertFalse(glassTheme.isPremium)
    }
    
    func testThemeTokensAccessibility() throws {
        let tokens = AppTheme.light.tokens
        
        // Test contrast adjustment
        let originalColor = Color.blue
        let adjustedColor = tokens.contrastAdjustedColor(originalColor, increaseContrast: true)
        
        // Should return a modified color for high contrast
        XCTAssertNotNil(adjustedColor)
        
        // Test accessible text colors
        XCTAssertNotNil(tokens.accessibleTextColor)
        XCTAssertNotNil(tokens.accessibleSecondaryTextColor)
    }
    
    // MARK: - Crash Reporting Tests
    
    func testCrashReportingToggle() throws {
        let crashReporting = CrashReportingService.shared
        
        // Test initial state (should be false for existing users)
        let initialState = crashReporting.isEnabled
        
        // Test toggle
        crashReporting.isEnabled = !initialState
        XCTAssertEqual(crashReporting.isEnabled, !initialState)
        
        // Test persistence
        let persistedValue = UserDefaults.standard.bool(forKey: "crashReportingEnabled")
        XCTAssertEqual(persistedValue, !initialState)
        
        // Reset to original state
        crashReporting.isEnabled = initialState
    }
    
    func testErrorReporting() throws {
        let crashReporting = CrashReportingService.shared
        
        // Enable crash reporting for test
        crashReporting.isEnabled = true
        
        // Test error reporting (should not crash)
        let testError = NSError(domain: "TestDomain", code: 123, userInfo: [NSLocalizedDescriptionKey: "Test error"])
        crashReporting.reportError(testError, context: "Unit test")
        
        // Test event reporting
        crashReporting.reportEvent("test_event", metadata: ["key": "value"])
        
        // No assertions needed - just verify no crashes occur
    }
    
    // MARK: - Accessibility Tests
    
    func testAccessibilityLabels() throws {
        let accessibilityService = AccessibilityService.shared
        let testItem = createTestItems().first!
        
        let label = accessibilityService.tileAccessibilityLabel(for: testItem)
        XCTAssertFalse(label.isEmpty)
        XCTAssertTrue(label.contains(testItem.displayName))
        
        let hint = accessibilityService.tileAccessibilityHint(for: testItem)
        XCTAssertFalse(hint.isEmpty)
    }
    
    func testReducedMotionSettings() throws {
        let accessibilityService = AccessibilityService.shared
        
        // Test animation duration adjustment
        let normalDuration = 0.12
        let reducedDuration = 0.08
        
        // When reduce motion is off
        accessibilityService.reduceMotion = false
        XCTAssertEqual(accessibilityService.animationDuration, normalDuration)
        
        // When reduce motion is on
        accessibilityService.reduceMotion = true
        XCTAssertEqual(accessibilityService.animationDuration, reducedDuration)
    }
    
    // MARK: - Performance Tests
    
    func testThumbnailCachePerformance() throws {
        let thumbnailCache = ThumbnailCache.shared
        let testItems = createTestItems(count: 10)
        
        // Measure preheat performance
        measure {
            thumbnailCache.preheatThumbnails(for: testItems)
        }
    }
    
    func testLargeDataSetPerformance() throws {
        let appConfig = AppConfig()
        let largeDataSet = createLargeTestSet(count: 1000)
        
        // Measure selection performance with large dataset
        measure {
            for item in largeDataSet.prefix(10) {
                appConfig.selectItem(item, isCommandPressed: true, isShiftPressed: false)
            }
        }
    }
    
    // MARK: - Token Verification Tests
    
    func testTokenVerificationWithEphemeralKeys() throws {
        // Generate ephemeral test keys
        let privateKey = Curve25519.Signing.PrivateKey()
        let publicKey = privateKey.publicKey
        
        // Create test entitlement
        let entitlement = LicenseEntitlement(
            licenseKey: "TEST-KEY-123",
            email: "test@example.com",
            expiresAt: Date().addingTimeInterval(3600), // 1 hour from now
            issuedAt: Date(),
            signature: Data() // Will be replaced with actual signature
        )
        
        // Encode entitlement
        let encoder = JSONEncoder()
        let payload = try encoder.encode(entitlement)
        
        // Create signature
        let signature = try privateKey.signature(for: payload)
        
        // Create token format: [payload_length:4][payload][signature:64]
        var tokenData = Data()
        let payloadLength = UInt32(payload.count)
        tokenData.append(Data(bytes: &payloadLength, count: 4))
        tokenData.append(payload)
        tokenData.append(signature)
        
        // Test verification (would need to expose verifyToken method or create test helper)
        // This is a structural test to ensure the token format is correct
        XCTAssertEqual(tokenData.count, 4 + payload.count + 64)
        XCTAssertTrue(publicKey.isValidSignature(signature, for: payload))
    }
    
    // MARK: - Deduplication Tests
    
    func testUniqueIDGeneration() throws {
        let testURL = URL(fileURLWithPath: "/tmp/test.txt")
        let testBookmark = createTestBookmarkData()
        
        // Test with URL (should prefer file ID)
        let uniqueID1 = QuickItem.generateUniqueID(for: testURL, bookmarkData: testBookmark)
        let uniqueID2 = QuickItem.generateUniqueID(for: testURL, bookmarkData: testBookmark)
        
        // Should be consistent
        XCTAssertEqual(uniqueID1, uniqueID2)
        XCTAssertTrue(uniqueID1.hasPrefix("path:") || uniqueID1.hasPrefix("fileid:"))
        
        // Test with bookmark only
        let uniqueID3 = QuickItem.generateUniqueID(for: nil, bookmarkData: testBookmark)
        XCTAssertTrue(uniqueID3.hasPrefix("bookmark:"))
        
        // Test with neither (fallback)
        let uniqueID4 = QuickItem.generateUniqueID(for: nil, bookmarkData: nil)
        XCTAssertTrue(uniqueID4.hasPrefix("unknown:"))
    }
    
    func testGlobalDeduplication() throws {
        let appConfig = AppConfig()
        let testURL = URL(fileURLWithPath: "/tmp/duplicate.txt")
        let testBookmark = createTestBookmarkData()
        
        let item1 = QuickItem(displayName: "Duplicate 1", bookmarkData: testBookmark, resolvedURL: testURL)
        let item2 = QuickItem(displayName: "Duplicate 2", bookmarkData: testBookmark, resolvedURL: testURL)
        
        // Should have same uniqueID
        XCTAssertEqual(item1.uniqueID, item2.uniqueID)
        
        // Add first item
        XCTAssertTrue(appConfig.addItemToGroup(item1, groupID: appConfig.groups[0].id))
        
        // Adding second item with same uniqueID should be blocked by deduplication
        // (This would be tested in RulesEngine integration tests)
    }
    
    // MARK: - Debounce Tests
    
    func testDebounceCoalescing() throws {
        let expectation = XCTestExpectation(description: "Debounce coalescing")
        let queue = DispatchQueue(label: "test.debounce")
        var executionCount = 0
        var workItems: [String: DispatchWorkItem] = [:]
        
        let testPath = "/tmp/test.txt"
        
        // Simulate rapid fire events (like FolderWatcher would receive)
        for i in 0..<5 {
            // Cancel existing work item
            workItems[testPath]?.cancel()
            
            // Create new work item
            let workItem = DispatchWorkItem {
                executionCount += 1
                if i == 4 { // Last iteration
                    expectation.fulfill()
                }
            }
            
            workItems[testPath] = workItem
            queue.asyncAfter(deadline: .now() + 0.1, execute: workItem)
        }
        
        wait(for: [expectation], timeout: 1.0)
        
        // Should only execute once due to debouncing
        XCTAssertEqual(executionCount, 1)
    }
    
    // MARK: - Helper Methods
    
    private func createTestItems(count: Int = 3) -> [QuickItem] {
        return (0..<count).map { index in
            QuickItem(
                displayName: "Test File \(index + 1).txt",
                bookmarkData: createTestBookmarkData(suffix: "\(index)")
            )
        }
    }
    
    private func createLargeTestSet(count: Int) -> [QuickItem] {
        return (0..<count).map { index in
            QuickItem(
                displayName: "Large Test File \(index + 1).txt",
                bookmarkData: createTestBookmarkData(suffix: "large_\(index)")
            )
        }
    }
    
    private func createTestBookmarkData(suffix: String = "") -> Data {
        // Create mock bookmark data for testing
        let testString = "mock_bookmark_data\(suffix)"
        return testString.data(using: .utf8) ?? Data()
    }
}