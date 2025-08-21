# QuickFolder v0.1 - Project Structure

## 📁 Complete File Tree

```
QuickFolder/
├── QuickFolder.xcodeproj/
│   └── project.pbxproj                 # Xcode project configuration
├── QuickFolder/
│   ├── QuickFolderApp.swift           # App entry point & scene configuration
│   ├── AppWindow.swift                # Window configuration helpers
│   ├── ContentView.swift              # Main panel UI with toolbar & license status
│   ├── ItemGridView.swift             # Grid, tiles, drag/drop, Quick Look
│   ├── Models/
│   │   ├── QuickItem.swift            # File/folder item with bookmark data
│   │   └── AppConfig.swift            # App settings & per-display frames
│   ├── Services/
│   │   ├── BookmarkStore.swift        # Security-scoped bookmark management
│   │   ├── Persistence.swift          # JSON config save/load
│   │   ├── QuickLookService.swift     # Preview & thumbnail generation
│   │   ├── EdgeSnapper.swift          # Window edge snapping logic
│   │   ├── LicenseManager.swift       # License validation & trial management
│   │   ├── LemonSqueezyService.swift  # Lemon Squeezy API integration
│   │   └── UpdateManager.swift        # Sparkle 2 automatic updates
│   ├── UI/
│   │   ├── Theme.swift                # Light/Dark/Glass theme system
│   │   ├── OnboardingView.swift       # 2-step first-launch flow
│   │   ├── PreferencesView.swift      # Settings sheet with license tab
│   │   └── LicenseView.swift          # License management interface
│   ├── Assets.xcassets/               # App icon & accent color
│   ├── QuickFolder.entitlements       # Sandbox permissions
│   └── Info.plist                     # App metadata & Sparkle config
├── scripts/                           # Build and deployment scripts
│   ├── generate_keys.sh               # EdDSA key pair generation
│   ├── sign_update.sh                 # Update signing for Sparkle
│   ├── test_updates.sh                # Local update testing setup
│   ├── build_zip.sh                   # Signed ZIP for Sparkle updates
│   ├── make_dmg.sh                    # Branded DMG creation
│   ├── notarize_and_staple.sh         # Apple notarization & stapling
│   └── ExportOptions.plist            # Xcode export configuration
├── Assets/                            # Release assets
│   └── DMGBackground.png              # DMG background image
├── appcast.xml                        # Sparkle update feed
├── release.sh                         # One-click release pipeline
├── README.md                          # User documentation
├── build.sh                           # Build helper script
└── PROJECT_STRUCTURE.md               # This file
```

## 🏗️ Architecture Overview

### Core Components

1. **QuickFolderApp.swift** - SwiftUI App entry point
   - Manages app lifecycle and window creation
   - Handles onboarding flow
   - Configures window properties

2. **ContentView.swift** - Main panel container
   - Toolbar with theme picker, pin toggle, preferences
   - Integrates window configuration
   - Handles panel pulse animation and toast messages

3. **ItemGridView.swift** - Core functionality
   - Drag & drop handling with 16-item cap
   - Grid layout with hover effects
   - Context menus and Quick Look integration
   - Empty state with quick-add buttons

### Data Layer

4. **AppConfig.swift** - Centralized app state
   - Theme, size, pin preferences
   - Per-display window positioning
   - Item collection management
   - Persistence coordination

5. **QuickItem.swift** - File/folder representation
   - Security-scoped bookmark data
   - Display metadata and NEW badge timing
   - URL resolution caching

### Services

6. **BookmarkStore.swift** - File access management
   - Creates/resolves security-scoped bookmarks
   - Handles file operations (open, reveal)
   - Bookmark rebinding for moved files

7. **Persistence.swift** - Data storage
   - JSON serialization to Application Support
   - Config migration and error handling

8. **EdgeSnapper.swift** - Window positioning
   - Edge snapping with 24pt threshold
   - Per-display position memory
   - Graceful fallback for display changes

9. **QuickLookService.swift** - Preview system
   - Thumbnail generation via QuickLookThumbnailing
   - QLPreviewPanel integration
   - Fallback to Finder reveal

### UI Components

10. **Theme.swift** - Visual system
    - Light/Dark/Glass material definitions
    - Smooth crossfade animations (120-150ms)
    - Theme-aware color helpers

11. **OnboardingView.swift** - First-run experience
    - 2-step guided setup
    - Theme selection integration

12. **PreferencesView.swift** - Settings interface
    - General tab: Theme, size, pin toggles with license gates
    - License tab integration
    - Clean tabbed modal presentation

13. **LicenseManager.swift** - License system core
    - Trial management (7-day from first launch)
    - License activation with Keychain storage
    - Offline validation with 72-hour grace period
    - Status tracking: .trial, .pro, .free

14. **LemonSqueezyService.swift** - Payment integration
    - Checkout URL handling
    - License verification API calls
    - Response parsing and error handling

15. **LicenseView.swift** - License management UI
    - Status display with visual indicators
    - Activation sheet with auto-detection
    - Pro feature benefits messaging
    - Buy/Activate/Restore actions

16. **UpdateManager.swift** - Sparkle 2 integration
    - Automatic update checking (24-hour intervals)
    - Background download and installation
    - User preference management
    - EdDSA signature verification

## 🔧 Key Technical Features

### Per-Display Memory
- Uses `CGDisplayCreateUUIDFromDisplayID` for stable display identification
- Stores window frames keyed by display UUID
- Graceful fallback to main display center on display changes

### NEW Badge Lifecycle
- Items show "NEW" badge for 10 minutes after creation
- Badge auto-clears on app relaunch
- Implemented via `isNewUntil` Date property

### Item Cap Management
- Hard limit of 16 items enforced at drop time
- Toast notification when limit reached
- Graceful handling of bulk drops

### Security-Scoped Bookmarks
- All file access uses sandboxed bookmarks
- Automatic bookmark resolution with caching
- Relocate flow for moved/missing files

### Edge Snapping
- 24pt snap threshold from screen edges
- 12pt inset from screen boundaries
- Smooth animation with position persistence

### Theme System
- Instant theme switching with crossfade
- Glass theme uses `NSVisualEffectView.Material.hudWindow` (Pro only)
- Maintains text contrast across all themes
- License-gated theme availability

### License System
- **7-day trial**: Starts automatically on first launch
- **Secure storage**: Encrypted license data in macOS Keychain
- **Offline grace**: 72-hour validation period for Pro users
- **Feature gates**: Glass theme, Launch at Login, Groups (when implemented)
- **Lemon Squeezy ready**: Complete API integration structure

### Automatic Updates (Sparkle 2)
- **EdDSA signing**: Cryptographically signed updates for security
- **Background updates**: Silent installation with user notification
- **Manual checks**: QuickFolder → Check for Updates... menu
- **User control**: Preferences toggle for automatic updates (default ON)
- **Local testing**: Complete test environment with scripts

## 🎯 Acceptance Criteria Status

✅ **Window Management**
- Per-display position/size persistence
- Edge snapping with smooth animation
- Floating panel behavior across Spaces

✅ **Visual Feedback**
- Hover highlights with 1.02x scale
- Panel pulse on successful drops
- NEW badges with 10-minute lifecycle

✅ **File Management**
- Security-scoped bookmarks for all items
- 16-item cap with toast notifications
- Context menu with Open/Reveal/Remove/Relocate

✅ **Theme System**
- Light/Dark/Glass with 120ms crossfades
- Consistent text contrast
- Preference persistence

✅ **Quick Look Integration**
- Spacebar preview with QLPreviewPanel
- Thumbnail generation via QuickLookThumbnailing
- Fallback to Finder reveal

✅ **Empty State**
- Smart quick-add buttons (Desktop, Downloads, Pick Folder)
- Helpful messaging and visual hierarchy

✅ **Onboarding**
- 2-step guided setup
- Theme selection integration
- First-launch detection

✅ **License System**
- 7-day trial starts automatically on first launch
- Secure license activation with Keychain storage
- Offline validation with 72-hour grace period
- Feature gates with clear UI indicators
- Lemon Squeezy integration ready for production

✅ **Automatic Updates (Sparkle 2)**
- In-app "Check for Updates..." menu item functional
- Signed appcast with EdDSA cryptographic verification
- Background installation with user notification
- Preferences integration with automatic toggle (default ON)
- Local testing environment with complete workflow

✅ **Release & Distribution Pipeline**
- One-click release: `./release.sh` → signed, notarized DMG
- Code signing with Developer ID and hardened runtime
- Apple notarization with automatic stapling
- Branded DMG creation with professional layout
- Fresh machine installation with no Gatekeeper warnings

## 🚀 Build & Run

1. Open `QuickFolder.xcodeproj` in Xcode 15.0+
2. Select your development team
3. Build and run (⌘R)

The app will create its config directory at:
`~/Library/Application Support/QuickFolder/config.json`