# QuickFolder - Sparkle 2 Integration Setup

## 🚀 Complete Sparkle 2 Setup Guide

This guide walks you through setting up automatic updates for QuickFolder using Sparkle 2 with EdDSA signing.

---

## 📋 Prerequisites

- Xcode 15.0 or later
- macOS 13.0 or later (deployment target)
- Access to a web server for hosting updates

---

## 🔧 Step 1: Add Sparkle 2 via Swift Package Manager

### In Xcode:

1. **Open QuickFolder.xcodeproj**
2. **File → Add Package Dependencies...**
3. **Enter URL**: `https://github.com/sparkle-project/Sparkle`
4. **Version**: Select "Up to Next Major Version" with minimum 2.0.0
5. **Add to Target**: Select "QuickFolder"
6. **Add Package**

### Verify Installation:
- Check that `Sparkle` appears in Project Navigator under "Package Dependencies"
- Ensure `UpdateManager.swift` compiles without errors

---

## 🔐 Step 2: Generate EdDSA Key Pair

### Option A: Using Provided Script (Recommended)
```bash
cd /path/to/quickfolder
./scripts/generate_keys.sh
```

### Option B: Manual Generation
```bash
# If you have Sparkle installed via Homebrew
generate_keys

# Or use the tool from Sparkle framework
/path/to/Sparkle.framework/Versions/B/Resources/generate_keys
```

### Secure Your Keys:
```bash
# Move private key to secure location (NEVER commit to git)
mv private_key ~/.quickfolder_private_key
chmod 600 ~/.quickfolder_private_key

# Keep public key for app configuration
# The public key can be safely committed to your repository
```

---

## 📝 Step 3: Configure Info.plist

Update `QuickFolder/Info.plist` with your public key:

```xml
<key>SUPublicEDKey</key>
<string>YOUR_ACTUAL_PUBLIC_KEY_HERE</string>
```

Replace `PLACEHOLDER_PUBLIC_KEY` with the public key generated in Step 2.

### Other Sparkle Settings (already configured):
- `SUFeedURL`: Update with your actual appcast URL
- `SUEnableAutomaticChecks`: Enabled by default
- `SUAutomaticallyUpdate`: Enabled by default
- `SUScheduledCheckInterval`: 24 hours (86400 seconds)

---

## 🌐 Step 4: Setup Appcast Hosting

### 1. Update Appcast URL
In `UpdateManager.swift`, update the feed URL:
```swift
func feedURLString(for updater: SPUUpdater) -> String? {
    return "https://your-actual-domain.com/quickfolder/appcast.xml"
}
```

### 2. Host Appcast File
Upload `appcast.xml` to your web server at the URL specified above.

### 3. Directory Structure (on your server):
```
your-domain.com/
└── quickfolder/
    ├── appcast.xml          # Update feed
    └── releases/
        ├── QuickFolder-0.1.0.zip
        ├── QuickFolder-0.1.1.zip
        └── ...
```

---

## 📦 Step 5: Build and Sign Updates

### Build and Sign New Version:
```bash
cd /path/to/quickfolder
./scripts/sign_update.sh 0.1.1
```

This script will:
1. Build the app in Release configuration
2. Create a signed ZIP archive
3. Generate the signature for appcast.xml
4. Provide the appcast entry to add

### Manual Process:
```bash
# 1. Build the app
xcodebuild -project QuickFolder.xcodeproj \
           -scheme QuickFolder \
           -configuration Release \
           build

# 2. Create ZIP archive
cd build/Release
zip -r QuickFolder-0.1.1.zip QuickFolder.app --symlinks

# 3. Sign the update
sign_update QuickFolder-0.1.1.zip ~/.quickfolder_private_key
```

---

## 🧪 Step 6: Testing Updates

### Local Testing Setup:

1. **Create Test Appcast**:
   ```bash
   # Copy appcast.xml to a local test file
   cp appcast.xml test_appcast.xml
   
   # Update version number to something higher than current
   # Update signature with your signed test build
   ```

2. **Temporary Local Server**:
   ```bash
   # Serve files locally for testing
   python3 -m http.server 8000
   # Access at http://localhost:8000/test_appcast.xml
   ```

3. **Update Feed URL Temporarily**:
   ```swift
   // In UpdateManager.swift, temporarily change:
   return "http://localhost:8000/test_appcast.xml"
   ```

4. **Test Update Flow**:
   - Build and run the app
   - Go to QuickFolder → Check for Updates...
   - Verify update detection and installation

### Production Testing:
1. Deploy a test version with higher version number
2. Test on a clean macOS installation
3. Verify automatic background updates work
4. Test manual "Check for Updates" menu item

---

## 🔒 Security Best Practices

### Private Key Security:
- ✅ **NEVER** commit private key to version control
- ✅ Store in secure location (`~/.quickfolder_private_key`)
- ✅ Set restrictive permissions (`chmod 600`)
- ✅ Consider using a password manager or secure vault
- ✅ Backup securely (losing it means you can't sign updates)

### Update Distribution:
- ✅ Use HTTPS for all update URLs
- ✅ Verify signatures before deployment
- ✅ Test updates on clean systems
- ✅ Monitor update success rates

---

## 📊 Monitoring and Analytics

### Built-in Logging:
The `UpdateManager` includes console logging for:
- Update checks
- Update availability
- Installation progress
- Errors and failures

### Custom Analytics (Optional):
You can extend `UpdateManager` to track:
- Update check frequency
- Update success/failure rates
- Version adoption rates

---

## 🚨 Troubleshooting

### Common Issues:

**"Update check failed"**
- Verify appcast URL is accessible
- Check network connectivity
- Validate appcast XML syntax

**"Invalid signature"**
- Ensure you're using the correct private key
- Verify the ZIP file wasn't corrupted
- Check that public key in Info.plist matches private key

**"No updates found"**
- Verify version numbers in appcast are higher than current
- Check `sparkle:version` and `sparkle:shortVersionString`
- Ensure minimum system version requirements are met

**"Update won't install"**
- Check app permissions and sandbox entitlements
- Verify ZIP archive contains valid app bundle
- Ensure sufficient disk space

### Debug Mode:
Enable verbose Sparkle logging by setting environment variable:
```bash
export SPARKLE_LOG_LEVEL=debug
```

---

## 📋 Deployment Checklist

### Before Release:
- [ ] EdDSA keys generated and secured
- [ ] Public key added to Info.plist
- [ ] Appcast URL updated in code
- [ ] Test appcast deployed and accessible
- [ ] Update signing script tested
- [ ] Local update test successful

### For Each Update:
- [ ] Version number incremented
- [ ] App built in Release configuration
- [ ] Update signed with private key
- [ ] ZIP archive uploaded to server
- [ ] Appcast.xml updated with new entry
- [ ] Signature verified in appcast
- [ ] Update tested on clean system

---

## 🎯 Production Configuration

### Final Steps:
1. **Replace placeholder URLs** in code and appcast
2. **Add real public key** to Info.plist
3. **Deploy appcast** to production server
4. **Test end-to-end** update flow
5. **Monitor** update success rates

### Recommended Server Setup:
- Use CDN for global distribution
- Enable HTTPS with valid SSL certificate
- Set appropriate cache headers for appcast.xml
- Monitor server logs for update requests

---

## 📚 Additional Resources

- [Sparkle 2 Documentation](https://sparkle-project.org/documentation/)
- [EdDSA Signing Guide](https://sparkle-project.org/documentation/signing/)
- [Appcast Format Reference](https://sparkle-project.org/documentation/publishing/)
- [Sandboxing with Sparkle](https://sparkle-project.org/documentation/sandboxing/)

---

## ✅ Verification

Your Sparkle integration is complete when:
- ✅ App builds without Sparkle-related errors
- ✅ "Check for Updates" menu item appears and works
- ✅ Automatic update preferences are functional
- ✅ Test update installs successfully
- ✅ App relaunches cleanly after update
- ✅ All preferences and data are preserved

**🎉 Congratulations! QuickFolder now has professional automatic updates with Sparkle 2!**