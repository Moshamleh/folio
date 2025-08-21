# QuickFolder v0.1

A gorgeous floating folder you can pin anywhere for instant access to your stuff.

## What's New in v0.1
- **Drag-out Support**: Drag files directly from QuickFolder to other apps (Mail, Messages, etc.)
- **Drag Reorder**: Rearrange tiles by dragging within groups
- **Menu Bar Integration**: Optional status bar item for quick access
- **Export/Import Config**: Portable .quickfolder files for easy setup sharing
- **Watch Folders & Rules**: Auto-organize new files from Downloads, Desktop (Pro)
- **Custom Labels**: Add nicknames to tiles while preserving original filenames
- **Multi-Select**: ⌘-click and Shift-click support with batch operations
- **Copy Operations**: Right-click to copy file paths or filenames to clipboard

## Features

### Free Version
- **Floating Panel**: Always accessible, works across Spaces and Full Screen apps
- **Security-Scoped Bookmarks**: Secure file access that survives file moves
- **Light & Dark Themes**: Clean, native macOS appearance
- **Edge Snapping**: Automatically snaps to screen edges for clean positioning
- **Quick Look**: Spacebar to preview files without opening them
- **Per-Display Memory**: Remembers window position and size for each display
- **Smart Empty State**: Quick-add common locations (Desktop, Downloads)
- **Visual Feedback**: Subtle hover effects and drop animations
- **Single Group**: Main group with up to 16 items

### Pro Version (7-day free trial)
- **All Free features** plus:
- **Up to 4 Groups**: Organize items into categories for better workflow
- **Watch Folders & Rules**: Automatically organize new files from Downloads, Desktop, etc.
- **Glass Theme**: Beautiful translucent appearance
- **Launch at Login**: Instant access when you start your Mac
- **Priority Support**: Get help when you need it

## Performance Gates

QuickFolder ships with measurable performance guardrails enforced in CI:

- Cold start: must be <= 1000 ms
- Idle memory: must be <= 50 MB
- Cmd Palette: collected only. Target < 300 ms (aim 200 ms warm)

How it's measured
1. We instrument the app using os_signpost and emit PERF lines to the unified log when `QFPERF=1`:
   - ColdStartMs: time from process launch to first ContentView paint
   - PanelOpenMs: time to open the main panel from a hidden state
   - IdleMB: resident memory sampled ~1.2s after first paint
2. `make perf` builds and launches the app, streams logs, and writes `artifacts/perf/latest.json`:

```json
{
  "coldStartMs": 850,
  "panelOpenMs": 120,
  "idleMB": 38,
  "cmdPaletteOpenMs": 180
}
```

CI enforcement
- The GitHub Actions workflow runs build, tests, and perf and fails the PR if thresholds are exceeded.

Run locally
```bash
make build
make perf
cat artifacts/perf/latest.json
```

---

## Build Instructions

1. Open `QuickFolder.xcodeproj` in Xcode 15.0 or later
2. Select your development team in the project settings
3. Build and run (⌘R)

**Requirements:**
- macOS 13.0 or later
- Xcode 15.0 or later

## Usage

### First Launch
- Complete the 2-step onboarding to get started
- Your 7-day Pro trial starts automatically
- Choose your preferred theme and start adding files

### Adding Items
- **Drag & Drop**: Drag files/folders from Finder into the panel
- **Quick Add**: Use empty state buttons for Desktop, Downloads, or custom folders
- **Limit**: Maximum 16 items in v0.1

### Managing Items
- **Double-click**: Open with default app
- **Right-click**: Context menu with Open, Reveal in Finder, Copy Path/Filename, Edit Label, Remove, Relocate
- **Spacebar**: Quick Look preview (select item first)
- **Custom Labels**: Add nicknames to tiles while preserving original filenames
- **Multi-Select**: ⌘-click or Shift-click to select multiple items
- **Drag Reorder**: Drag tiles to reorder within groups
- **Relocate**: If a file moves, use "Relocate…" to rebind the bookmark

### Watch Folders & Rules (Pro)
- **Automatic Organization**: Monitor folders like Downloads, Desktop for new files
- **Smart Rules**: Auto-sort by file type (Screenshots → Screenshots, Images → Images, PDFs → Docs)
- **Reference or Move**: Choose to add references only or physically move files to destinations
- **Recursive Monitoring**: Watch subfolders for comprehensive coverage
- **Duplicate Detection**: Prevents adding the same file multiple times
- **iCloud Support**: Handles iCloud placeholders with spinner badges until downloaded
- **Performance Optimized**: 300ms debouncing, background processing, <2s cold start

#### Setting Up Watch Folders
1. **Preferences → Watch**: Add folders to monitor (Downloads, Desktop, etc.)
2. **Toggle Controls**: Enable/disable watching and recursive monitoring per folder
3. **Performance**: Recursive watching uses more resources but catches all new files

#### Configuring Rules
1. **Preferences → Rules**: Three default rules process files in order:
   - **Screenshots** → Screenshots group (matches "Screen Shot" prefix or screenshot UTType)
   - **Images** → Images group (matches image UTTypes like JPEG, PNG, etc.)
   - **PDFs** → Docs group (matches PDF UTType)
2. **Rule Actions**:
   - **Reference Only** (default): Adds bookmark to group, file stays in original location
   - **Also Move**: Physically moves file to chosen destination folder
3. **Smart Matching**: First matching rule wins, no further processing
4. **Error Handling**: Move failures show toast but keep app consistent

#### How It Works
- **File Detection**: FSEvents monitors watched folders for new/renamed files
- **Filtering**: Ignores temporary files (.download, .crdownload, .part, hidden files)
- **Rule Processing**: Files matched against rules in priority order
- **Deduplication**: Global duplicate detection across all groups prevents re-adding
- **Toast Notifications**: "Auto-added 'filename' to Group (from Downloads)" feedback
- **iCloud Integration**: Spinner badges for pending downloads, automatic retry

### Customization
- **Themes**: Light, Dark (Free) + Glass (Pro) with smooth crossfades
- **Window Size**: Small, Medium, Large presets
- **Pin Toggle**: Keep above other windows or allow normal layering
- **Launch at Login**: Pro feature for instant access
- **Edge Snapping**: Drag near screen edges to auto-snap with 12pt inset

### License Management
- **Ed25519 Token Verification**: Cryptographic license validation using CryptoKit
- **Preferences > License**: View trial status, activate Pro license
- **Clock Tampering Protection**: Server timestamp validation prevents backdating
- **Offline Grace**: 72-hour offline validation for Pro users
- **Secure Storage**: License data encrypted in macOS Keychain

### Automatic Updates
- **Sparkle 2 Integration**: Secure, signed automatic updates with EdDSA verification
- **Configurable Auto-Install**: Toggle automatic installation in Preferences > Updates
- **Background Updates**: Silent installation with user notification
- **Manual Check**: QuickFolder → Check for Updates...
- **SUPublicEDKey**: Update signature verification configured in Info.plist
- **No System Profiling**: Privacy-focused update checking

## Release & Distribution

### Prerequisites
Before creating a release, ensure you have:

1. **Apple Developer Account** with valid certificates
2. **Developer ID Application Certificate** installed in Keychain
3. **App-Specific Password** for notarization
4. **Notary Profile** configured with notarytool

### Setup Certificates & Notarization

#### 1. Developer ID Certificate
```bash
# Check available certificates
security find-identity -v -p codesigning

# Look for: "Developer ID Application: Your Name (TEAMID)"
```

#### 2. Configure Notarization Profile
```bash
# Create notary profile (one-time setup)
xcrun notarytool store-credentials AC_NOTARY \
    --apple-id your-apple-id@example.com \
    --team-id YOUR_TEAM_ID \
    --password your-app-specific-password
```

#### 3. Update Release Scripts
Edit the following files with your actual values:
- `scripts/build_zip.sh` - Update `DEVELOPER_ID`
- `scripts/make_dmg.sh` - Update `DEVELOPER_ID`
- `scripts/ExportOptions.plist` - Update `teamID`

### Release Process

#### One-Click Release (Recommended)
```bash
# Full release with notarization
./release.sh 0.1.0

# Testing release (skip notarization)
./release.sh 0.1.0 skip-notarization
```

#### Manual Step-by-Step
```bash
# 1. Build signed ZIP for Sparkle updates
./scripts/build_zip.sh 0.1.0

# 2. Create branded DMG
./scripts/make_dmg.sh 0.1.0

# 3. Notarize and staple (optional)
./scripts/notarize_and_staple.sh 0.1.0
```

### Release Outputs
The release process creates:
- `dist/QuickFolder-X.Y.Z.zip` - Signed ZIP for Sparkle updates
- `dist/QuickFolder-X.Y.Z.dmg` - Branded DMG for user distribution
- `dist/appcast_entry_X.Y.Z.xml` - Entry for appcast.xml

### Distribution Checklist
- [ ] Test DMG on clean macOS installation
- [ ] Verify no Gatekeeper warnings appear
- [ ] Upload ZIP to update server
- [ ] Update appcast.xml with new entry
- [ ] Test Sparkle update flow
- [ ] Distribute DMG to users

## Technical Details

### Per-Display Memory
QuickFolder uses `CGDisplayCreateUUIDFromDisplayID` to create stable, hardware-based identifiers for each display. Window position and size are stored per-display in the config file. When you unplug/plug monitors or change display arrangements, QuickFolder automatically detects the change and either restores the saved position for that display or gracefully falls back to centering on the main display. This ensures you never lose your window or have it appear off-screen.

### NEW Badge Lifecycle  
When you add items to QuickFolder, they show a small red "NEW" badge in the top-right corner of their tile. This badge automatically disappears after 10 minutes OR when you relaunch the app (whichever comes first). The badge helps you quickly identify recently added items without being permanently distracting.

### Item Cap
v0.1 enforces a hard limit of 16 items to maintain focus and performance. When you try to add more items (via drag & drop or quick-add buttons), QuickFolder accepts items up to the remaining slots, then shows a non-blocking toast message: "Limit reached in v0.1 (16 items)". The "+ Add" button becomes disabled when at capacity. This prevents the app from becoming a cluttered file browser while ensuring a smooth experience.

### Data Storage
Configuration is stored at:
```
~/Library/Application Support/QuickFolder/config.json
```

This includes:
- Security-scoped bookmark data
- Theme and size preferences
- Per-display window frames
- Item metadata

### Security
- App Sandbox enabled
- RAII security-scoped bookmark lifecycle management
- Ed25519 cryptographic license verification
- No analytics or telemetry
- Thumbnail cache capped at 200MB with LRU cleanup

## Troubleshooting

### Items Show "Not Found"
If files have been moved or renamed:
1. Right-click the item
2. Select "Relocate…"
3. Navigate to the new location
4. The bookmark will be updated automatically

### Window Appears Off-Screen
QuickFolder automatically detects display changes and repositions windows safely. If issues persist, delete the config file to reset:
```bash
rm ~/Library/Application\ Support/QuickFolder/config.json
```

### Permissions Issues
Ensure QuickFolder has the necessary file access permissions in System Preferences > Privacy & Security > Files and Folders.

## Version History

### v0.1.0 (Current)
- Initial release
- Floating panel with edge snapping
- Security-scoped bookmarks
- Light/Dark/Glass themes
- Quick Look integration
- Per-display positioning
- 16-item capacity
- Smart empty state with quick-add actions

## License

[License information to be added]

---

Built with Swift, SwiftUI, and modern macOS APIs for a native, performant experience.