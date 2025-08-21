import XCTest
@testable import QuickFolder

class FolderCustomizationTests: XCTestCase {
    
    // MARK: - TileAppearance Tests
    
    func testTileAppearanceEncoding() throws {
        let appearance = TileAppearance(
            tint: .blue,
            overlayImageBookmark: Data([1, 2, 3, 4]),
            overlayPosition: .topRight,
            overlayScale: 0.75,
            overlayRounded: true
        )
        
        let encoder = JSONEncoder()
        let data = try encoder.encode(appearance)
        
        let decoder = JSONDecoder()
        let decoded = try decoder.decode(TileAppearance.self, from: data)
        
        XCTAssertEqual(decoded.tint, .blue)
        XCTAssertEqual(decoded.overlayImageBookmark, Data([1, 2, 3, 4]))
        XCTAssertEqual(decoded.overlayPosition, .topRight)
        XCTAssertEqual(decoded.overlayScale, 0.75)
        XCTAssertEqual(decoded.overlayRounded, true)
    }
    
    func testTileAppearanceDefaults() {
        let appearance = TileAppearance()
        
        XCTAssertNil(appearance.tint)
        XCTAssertNil(appearance.overlayImageBookmark)
        XCTAssertEqual(appearance.overlayPosition, .center)
        XCTAssertEqual(appearance.overlayScale, 1.0)
        XCTAssertEqual(appearance.overlayRounded, false)
    }
    
    func testTileAppearanceScaleClamping() {
        let tooSmall = TileAppearance(overlayScale: 0.1)
        XCTAssertEqual(tooSmall.overlayScale, 0.25)
        
        let tooLarge = TileAppearance(overlayScale: 2.0)
        XCTAssertEqual(tooLarge.overlayScale, 1.5)
        
        let justRight = TileAppearance(overlayScale: 1.0)
        XCTAssertEqual(justRight.overlayScale, 1.0)
    }
    
    // MARK: - TintOption Tests
    
    func testTintOptionColors() {
        XCTAssertNil(TintOption.none.color)
        XCTAssertNotNil(TintOption.blue.color)
        XCTAssertNotNil(TintOption.purple.color)
        XCTAssertNotNil(TintOption.pink.color)
        XCTAssertNotNil(TintOption.orange.color)
        XCTAssertNotNil(TintOption.green.color)
    }
    
    func testTintOptionDisplayNames() {
        XCTAssertEqual(TintOption.none.displayName, "None")
        XCTAssertEqual(TintOption.blue.displayName, "Blue")
        XCTAssertEqual(TintOption.purple.displayName, "Purple")
        XCTAssertEqual(TintOption.pink.displayName, "Pink")
        XCTAssertEqual(TintOption.orange.displayName, "Orange")
        XCTAssertEqual(TintOption.green.displayName, "Green")
    }
    
    // MARK: - OverlayPosition Tests
    
    func testOverlayPositionDisplayNames() {
        XCTAssertEqual(OverlayPosition.center.displayName, "Center")
        XCTAssertEqual(OverlayPosition.topRight.displayName, "Top Right")
    }
    
    // MARK: - QuickItem Integration Tests
    
    func testQuickItemWithTileAppearance() throws {
        let bookmarkData = Data([5, 6, 7, 8])
        let url = URL(fileURLWithPath: "/tmp/test")
        
        var item = QuickItem(
            displayName: "Test Item",
            bookmarkData: bookmarkData,
            resolvedURL: url
        )
        
        // Initially no appearance
        XCTAssertNil(item.tileAppearance)
        
        // Add appearance
        item.tileAppearance = TileAppearance(
            tint: .green,
            overlayPosition: .center,
            overlayScale: 1.25
        )
        
        XCTAssertNotNil(item.tileAppearance)
        XCTAssertEqual(item.tileAppearance?.tint, .green)
        XCTAssertEqual(item.tileAppearance?.overlayPosition, .center)
        XCTAssertEqual(item.tileAppearance?.overlayScale, 1.25)
    }
    
    func testQuickItemEncodingWithTileAppearance() throws {
        let bookmarkData = Data([9, 10, 11, 12])
        let url = URL(fileURLWithPath: "/tmp/test2")
        
        var item = QuickItem(
            displayName: "Test Item 2",
            bookmarkData: bookmarkData,
            resolvedURL: url
        )
        
        item.tileAppearance = TileAppearance(
            tint: .purple,
            overlayImageBookmark: Data([13, 14, 15, 16]),
            overlayPosition: .topRight,
            overlayScale: 0.5,
            overlayRounded: true
        )
        
        let encoder = JSONEncoder()
        let data = try encoder.encode(item)
        
        let decoder = JSONDecoder()
        let decoded = try decoder.decode(QuickItem.self, from: data)
        
        XCTAssertNotNil(decoded.tileAppearance)
        XCTAssertEqual(decoded.tileAppearance?.tint, .purple)
        XCTAssertEqual(decoded.tileAppearance?.overlayImageBookmark, Data([13, 14, 15, 16]))
        XCTAssertEqual(decoded.tileAppearance?.overlayPosition, .topRight)
        XCTAssertEqual(decoded.tileAppearance?.overlayScale, 0.5)
        XCTAssertEqual(decoded.tileAppearance?.overlayRounded, true)
    }
    
    func testQuickItemBackwardCompatibility() throws {
        // Simulate old JSON without tileAppearance
        let json = """
        {
            "id": "12345678-1234-1234-1234-123456789012",
            "displayName": "Old Item",
            "bookmarkData": "AQEBAA==",
            "createdAt": 0,
            "lastAccessedAt": 0,
            "bookmarkHash": "abc123",
            "uniqueID": "test123"
        }
        """.data(using: .utf8)!
        
        let decoder = JSONDecoder()
        let item = try decoder.decode(QuickItem.self, from: json)
        
        XCTAssertNil(item.tileAppearance)
        XCTAssertEqual(item.displayName, "Old Item")
    }
    
    // MARK: - Cache Key Generation Tests
    
    func testCustomTileCacheKeyGeneration() {
        let bookmarkData = Data([17, 18, 19, 20])
        let url = URL(fileURLWithPath: "/tmp/test3")
        
        var item = QuickItem(
            displayName: "Cache Test Item",
            bookmarkData: bookmarkData,
            resolvedURL: url
        )
        
        let service = FolderCustomizationService.shared
        
        // No custom appearance - should return nil
        XCTAssertNil(service.generateCustomTileCacheKey(for: item))
        
        // Add tint only
        item.tileAppearance = TileAppearance(tint: .blue)
        let tintKey = service.generateCustomTileCacheKey(for: item)
        XCTAssertNotNil(tintKey)
        XCTAssertTrue(tintKey!.contains("tint:blue"))
        XCTAssertTrue(tintKey!.hasSuffix("-tilecustom"))
        
        // Add overlay
        item.tileAppearance?.overlayImageBookmark = Data([21, 22, 23, 24])
        item.tileAppearance?.overlayPosition = .topRight
        item.tileAppearance?.overlayScale = 1.25
        item.tileAppearance?.overlayRounded = true
        
        let fullKey = service.generateCustomTileCacheKey(for: item)
        XCTAssertNotNil(fullKey)
        XCTAssertTrue(fullKey!.contains("tint:blue"))
        XCTAssertTrue(fullKey!.contains("overlay:"))
        XCTAssertTrue(fullKey!.contains("pos:topRight"))
        XCTAssertTrue(fullKey!.contains("scale:1.25"))
        XCTAssertTrue(fullKey!.contains("round:true"))
        XCTAssertTrue(fullKey!.hasSuffix("-tilecustom"))
    }
    
    func testCacheKeyConsistency() {
        let bookmarkData = Data([25, 26, 27, 28])
        let url = URL(fileURLWithPath: "/tmp/test4")
        
        var item1 = QuickItem(
            displayName: "Item 1",
            bookmarkData: bookmarkData,
            resolvedURL: url
        )
        
        var item2 = QuickItem(
            displayName: "Item 2",
            bookmarkData: bookmarkData,
            resolvedURL: url
        )
        
        // Same appearance should generate same cache key
        let appearance = TileAppearance(
            tint: .green,
            overlayImageBookmark: Data([29, 30, 31, 32]),
            overlayPosition: .center,
            overlayScale: 0.75,
            overlayRounded: false
        )
        
        item1.tileAppearance = appearance
        item2.tileAppearance = appearance
        
        let service = FolderCustomizationService.shared
        let key1 = service.generateCustomTileCacheKey(for: item1)
        let key2 = service.generateCustomTileCacheKey(for: item2)
        
        // Keys should be the same since items have same uniqueID and appearance
        XCTAssertEqual(key1, key2)
    }
    
    // MARK: - Brand Preset Tests
    
    func testBrandPresetLibrary() {
        let presets = BrandPreset.defaultLibrary
        
        // Should have 8 presets
        XCTAssertEqual(presets.count, 8)
        
        // Check specific presets exist
        XCTAssertTrue(presets.contains { $0.id == "youtube" })
        XCTAssertTrue(presets.contains { $0.id == "figma" })
        XCTAssertTrue(presets.contains { $0.id == "adobe" })
        XCTAssertTrue(presets.contains { $0.id == "notion" })
        XCTAssertTrue(presets.contains { $0.id == "spotify" })
        XCTAssertTrue(presets.contains { $0.id == "github" })
        XCTAssertTrue(presets.contains { $0.id == "xblue" })
        XCTAssertTrue(presets.contains { $0.id == "apple" })
        
        // All presets should have valid properties
        for preset in presets {
            XCTAssertFalse(preset.id.isEmpty)
            XCTAssertFalse(preset.name.isEmpty)
            XCTAssertTrue(preset.symbolScale >= 0.25 && preset.symbolScale <= 1.5)
        }
    }
    
    func testBrandPresetTintColors() {
        let youtube = BrandPreset.defaultLibrary.first { $0.id == "youtube" }!
        XCTAssertNotNil(youtube.tintColor)
        XCTAssertEqual(youtube.tintHex, "#FF0000")
        
        let figma = BrandPreset.defaultLibrary.first { $0.id == "figma" }!
        XCTAssertNotNil(figma.tintColor)
        XCTAssertEqual(figma.tintHex, "#7C3AED")
        
        let notion = BrandPreset.defaultLibrary.first { $0.id == "notion" }!
        XCTAssertNotNil(notion.tintColor)
        XCTAssertEqual(notion.tintHex, "#111111")
    }
    
    func testTileAppearanceFromPreset() {
        let youtubePreset = BrandPreset.defaultLibrary.first { $0.id == "youtube" }!
        let appearance = TileAppearance(from: youtubePreset)
        
        XCTAssertNotNil(appearance.tint)
        XCTAssertEqual(appearance.overlayPosition, .center)
        XCTAssertEqual(appearance.overlayScale, 0.9)
        XCTAssertEqual(appearance.overlayRounded, true)
        XCTAssertEqual(appearance.appliedPresetID, "youtube")
    }
    
    func testNSColorHexConversion() {
        // Test valid hex colors
        let red = NSColor(hex: "#FF0000")
        XCTAssertNotNil(red)
        
        let blue = NSColor(hex: "#0A84FF")
        XCTAssertNotNil(blue)
        
        let shortHex = NSColor(hex: "#F00")
        XCTAssertNotNil(shortHex)
        
        // Test invalid hex
        let invalid = NSColor(hex: "invalid")
        XCTAssertNil(invalid)
        
        let empty = NSColor(hex: "")
        XCTAssertNil(empty)
    }
    
    func testTileAppearancePresetPersistence() throws {
        // Create appearance from preset
        let preset = BrandPreset.defaultLibrary.first { $0.id == "spotify" }!
        var appearance = TileAppearance(from: preset)
        
        // appliedPresetID should not be persisted
        let encoder = JSONEncoder()
        let data = try encoder.encode(appearance)
        
        let decoder = JSONDecoder()
        let decoded = try decoder.decode(TileAppearance.self, from: data)
        
        // All properties should be preserved except appliedPresetID
        XCTAssertEqual(decoded.tint, appearance.tint)
        XCTAssertEqual(decoded.overlayPosition, appearance.overlayPosition)
        XCTAssertEqual(decoded.overlayScale, appearance.overlayScale)
        XCTAssertEqual(decoded.overlayRounded, appearance.overlayRounded)
        XCTAssertNil(decoded.appliedPresetID) // Should not be persisted
    }
    
    func testBrandPresetApplyToTileAppearance() {
        let service = FolderCustomizationService.shared
        var appearance = TileAppearance()
        
        // Apply YouTube preset
        let youtubePreset = BrandPreset.defaultLibrary.first { $0.id == "youtube" }!
        service.applyBrandPreset(youtubePreset, to: &appearance)
        
        XCTAssertNotNil(appearance.tint)
        XCTAssertNotNil(appearance.overlayImageBookmark) // Should have SF Symbol data
        XCTAssertEqual(appearance.overlayPosition, .center)
        XCTAssertEqual(appearance.overlayScale, 0.9)
        XCTAssertEqual(appearance.overlayRounded, true)
        XCTAssertEqual(appearance.appliedPresetID, "youtube")
    }
    
    func testSFSymbolOverlayCreation() {
        let service = FolderCustomizationService.shared
        
        // Test valid SF Symbol
        let playIcon = service.createSFSymbolOverlay(symbolName: "play.fill", pointSize: 32)
        XCTAssertNotNil(playIcon)
        
        // Test invalid SF Symbol
        let invalidIcon = service.createSFSymbolOverlay(symbolName: "invalid.symbol.name", pointSize: 32)
        XCTAssertNil(invalidIcon)
    }
}