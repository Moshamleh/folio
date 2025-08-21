# Folder Customization Feature - Acceptance Tests

## Overview
This document outlines the acceptance tests for the folder customization feature that allows users to customize folder tiles with tints and overlay images, with two scopes: Tile-only (app UI) and Apply-to-Finder (real folder icon).

## Test Categories

### 1. Data Model Tests ✅

#### TileAppearance Structure
- [x] **Encoding/Decoding**: TileAppearance struct properly encodes/decodes to/from JSON
- [x] **Default Values**: New TileAppearance has correct defaults (no tint, center position, 1.0 scale, not rounded)
- [x] **Scale Clamping**: overlayScale is clamped to 0.25-1.5 range
- [x] **Backward Compatibility**: QuickItem can decode from JSON without tileAppearance field

#### QuickItem Integration
- [x] **Optional Property**: tileAppearance is optional and nil by default
- [x] **Persistence**: tileAppearance persists across app restarts
- [x] **Custom Finder Icon Detection**: hasCustomFinderIcon property correctly detects custom icons

### 2. UI Components Tests

#### Context Menu
- [ ] **Menu Item Present**: "Customize Appearance…" appears in folder tile context menu
- [ ] **Conditional Reset**: "Reset Finder Icon" appears only when hasCustomFinderIcon is true
- [ ] **Sheet Presentation**: Tapping "Customize Appearance…" opens customization sheet

#### Customization Sheet
- [ ] **Scope Selector**: Segmented control switches between "Tile Only" and "Apply to Finder"
- [ ] **Tint Selection**: Grid of tint options (None, Blue, Purple, Pink, Orange, Green)
- [ ] **Image Picker**: "Choose Image…" button opens file picker for PNG/JPG/SVG
- [ ] **Overlay Controls**: Position, scale slider (25-150%), round mask toggle
- [ ] **Live Preview**: Preview updates immediately when settings change
- [ ] **Action Buttons**: Correct buttons shown based on scope (Save/Reset vs Apply/Reset)

#### Visual Feedback
- [ ] **Custom Badge**: "Custom" badge appears on tiles with custom Finder icons
- [ ] **Badge Tooltip**: Hovering over "Custom" badge shows "Custom Finder icon applied"
- [ ] **Badge Positioning**: Badges stack vertically (NEW above Custom)

### 3. Tile Rendering Tests

#### Base Functionality
- [ ] **No Customization**: Tiles without tileAppearance render normally
- [ ] **Tint Only**: Tiles with tint apply color overlay preserving highlights
- [ ] **Overlay Only**: Tiles with overlay image show positioned overlay
- [ ] **Combined**: Tiles with both tint and overlay apply both effects

#### Overlay Positioning
- [ ] **Center Position**: Overlay appears centered on tile
- [ ] **Top-Right Position**: Overlay appears in top-right corner with padding
- [ ] **Scale Variation**: Overlay scales correctly from 25% to 150%
- [ ] **Round Mask**: Round mask creates circular overlay when enabled

#### Performance
- [ ] **Off-Main Composition**: Image composition happens on background queue
- [ ] **Cache Integration**: Custom tiles use cache key with "-tilecustom" suffix
- [ ] **Cache Invalidation**: Changing appearance clears old cached version
- [ ] **UI Responsiveness**: UI remains responsive during composition

### 4. Finder Icon Application Tests

#### Apply to Finder
- [ ] **Icon Creation**: Custom icon created with multiple sizes (16-1024px)
- [ ] **Workspace Integration**: NSWorkspace.setIcon successfully applies icon
- [ ] **Security Scope**: Folder access uses security-scoped bookmark
- [ ] **Visual Verification**: Custom icon visible in Finder immediately

#### Reset Functionality
- [ ] **Icon Removal**: NSWorkspace.setIcon(nil) removes custom icon
- [ ] **System Default**: Folder reverts to system default icon
- [ ] **Tile Update**: Tile appearance also reset when Finder icon reset
- [ ] **Badge Removal**: "Custom" badge disappears after reset

### 5. Security & Error Handling Tests

#### Security Scopes
- [ ] **Folder Access**: Uses existing security-scoped bookmark for folder
- [ ] **Image Access**: Creates security-scoped bookmark for overlay image
- [ ] **RAII Pattern**: Security scopes properly released (no leaks)
- [ ] **Access Failure**: Graceful handling when bookmark resolution fails

#### Error Conditions
- [ ] **Missing Image**: No crash when overlay image file is deleted
- [ ] **Invalid Image**: Graceful handling of corrupted image files
- [ ] **Permission Denied**: Proper error handling for folder access denied
- [ ] **Disk Full**: Handles cache write failures gracefully

### 6. Integration Tests

#### Cache System
- [ ] **Key Generation**: Custom cache keys include all appearance parameters
- [ ] **Key Consistency**: Same appearance generates same cache key
- [ ] **Cache Hit**: Relaunch uses cached custom tiles
- [ ] **Cache Miss**: Changed appearance generates new cached version

#### App Configuration
- [ ] **Save Integration**: Changes saved via appConfig.saveConfiguration()
- [ ] **Group Support**: Works with both legacy items and group items
- [ ] **Multi-Selection**: Context menu handles single selection only for customization

### 7. Manual Acceptance Tests

#### End-to-End Workflow
1. **Setup**
   - [ ] Create test folder in temporary directory
   - [ ] Add folder to QuickFolder app
   - [ ] Verify folder appears as normal tile

2. **Tile-Only Customization**
   - [ ] Right-click tile → "Customize Appearance…"
   - [ ] Select "Tile Only" scope
   - [ ] Apply blue tint → verify preview updates
   - [ ] Choose overlay image → verify preview shows overlay
   - [ ] Adjust position to top-right → verify preview updates
   - [ ] Set scale to 75% → verify preview updates
   - [ ] Enable round mask → verify preview updates
   - [ ] Click "Save" → verify tile in grid shows customization
   - [ ] Restart app → verify customization persists
   - [ ] Check Finder → verify folder icon unchanged

3. **Apply to Finder**
   - [ ] Right-click customized tile → "Customize Appearance…"
   - [ ] Select "Apply to Finder" scope
   - [ ] Verify same settings shown
   - [ ] Click "Apply to Finder" → verify success
   - [ ] Check Finder → verify folder shows custom icon
   - [ ] Verify "Custom" badge appears on tile
   - [ ] Hover badge → verify tooltip shows

4. **Reset Operations**
   - [ ] Right-click tile → "Reset Finder Icon"
   - [ ] Verify Finder icon reverts to default
   - [ ] Verify "Custom" badge disappears
   - [ ] Verify tile appearance also reset

#### Edge Cases
- [ ] **Large Images**: Test with very large overlay images (>10MB)
- [ ] **Vector Images**: Test SVG overlay images get rasterized
- [ ] **Network Images**: Test with images on network drives
- [ ] **Permissions**: Test with read-only folders
- [ ] **Special Characters**: Test with folders containing special characters

## Success Criteria

### Core Functionality ✅
- [x] Data model supports tile appearance with proper encoding/decoding
- [x] UI components created and integrated
- [x] Context menu items added
- [x] Customization sheet implemented
- [x] Service layer for image composition and Finder icon application

### Performance Requirements
- [ ] Image composition completes within 500ms for typical images
- [ ] UI remains responsive during all operations
- [ ] Memory usage doesn't increase significantly with custom tiles
- [ ] Cache hit rate >90% for repeated tile views

### Quality Requirements
- [ ] No crashes under normal usage
- [ ] Graceful error handling for all failure modes
- [ ] Security-scoped access properly managed
- [ ] Visual quality of custom tiles matches expectations

### User Experience
- [ ] Intuitive UI flow from context menu to customization
- [ ] Live preview provides immediate feedback
- [ ] Clear distinction between tile-only and Finder scopes
- [ ] Appropriate visual feedback for applied customizations

## Test Environment Setup

### Prerequisites
- macOS 13.0+ (for modern SwiftUI features)
- Xcode 15.0+ (for building and testing)
- Test folder with write permissions
- Sample overlay images (PNG, JPG, SVG)

### Test Data
- Small PNG overlay (< 1MB)
- Large JPEG overlay (> 5MB)
- SVG vector overlay
- Corrupted image file
- Network-located image

### Verification Tools
- Finder (for visual verification of custom icons)
- Activity Monitor (for memory usage)
- Console app (for error logging)
- Instruments (for performance profiling)

## Notes

### Known Limitations
- SVG support requires rasterization (no vector preservation)
- Custom icons only visible in Finder, not other file browsers
- Overlay images must be accessible via security-scoped bookmarks
- Cache size limited by ThumbnailCache configuration

### Future Enhancements
- Additional tint colors
- More overlay positions (bottom-left, bottom-right)
- Gradient tints
- Multiple overlay images
- Icon templates/presets