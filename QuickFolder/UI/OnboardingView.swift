import SwiftUI
import AppKit

struct OnboardingView: View {
    @Binding var isPresented: Bool
    @EnvironmentObject var appConfig: AppConfig
    @State private var currentStep = 0
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(spacing: 8) {
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 48))
                    .foregroundColor(.accentColor)
                
                Text("Welcome to QuickFolder")
                    .font(.title2)
                    .fontWeight(.semibold)
                
                Text("Your gorgeous floating folder for instant access")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 32)
            .padding(.horizontal, 32)
            
            Spacer()
            
            // Steps
            TabView(selection: $currentStep) {
                // Step 1: Welcome + options
                VStack(spacing: 16) {
                    Image(systemName: "hand.draw")
                        .font(.system(size: 40))
                        .foregroundColor(.accentColor)
                    Text("Welcome")
                        .font(.headline)
                    Text("A few quick options to get you started.")
                        .font(.body)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)

                    VStack(alignment: .leading, spacing: 12) {
                        Toggle("Launch at Login", isOn: Binding(
                            get: { appConfig.launchAtLogin },
                            set: { newVal in
                                appConfig.launchAtLogin = newVal
                                let ok = LaunchAtLoginService.shared.setEnabled(newVal)
                                if !ok {
                                    // Revert and toast
                                    appConfig.launchAtLogin = false
                                    NotificationCenter.default.post(name: NSNotification.Name("ShowToast"), object: nil, userInfo: ["message": "Couldn't enable Launch at Login."])
                                }
                                appConfig.saveConfiguration()
                            }
                        ))
                        Toggle("Show Downloads in menu", isOn: $appConfig.showDownloadsInMenu)
                    }
                    .padding(.horizontal, 24)

                    HStack(spacing: 12) {
                        Button("Pin Desktop") { pinFolder(for: .desktopDirectory) }
                        Button("Pin Downloads") { pinFolder(for: .downloadsDirectory) }
                        Button("Choose Folder…") { chooseAndPinFolder() }
                    }
                }
                .tag(0)

                // Step 2: Shortcuts
                VStack(spacing: 16) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 40))
                        .foregroundColor(.accentColor)
                    Text("Shortcuts")
                        .font(.headline)
                    Text("⌘0 Show, ⌘N New File, ⌘O Open, ⌘F Focus Search, Space Quick Look")
                        .font(.body)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                }
                .tag(1)
            }
            .frame(height: 200)
            
            Spacer()
            
            // Navigation
            HStack {
                if currentStep > 0 {
                    Button("Back") {
                        withAnimation {
                            currentStep -= 1
                        }
                    }
                    .buttonStyle(.borderless)
                }
                
                Spacer()
                
                // Step indicators
                HStack(spacing: 8) {
                    ForEach(0..<2, id: \.self) { step in
                        Circle()
                            .fill(step == currentStep ? Color.accentColor : Color.secondary.opacity(0.3))
                            .frame(width: 8, height: 8)
                    }
                }
                
                Spacer()
                
                if currentStep < 1 {
                    Button("Next") {
                        withAnimation { currentStep += 1 }
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button("Finish") {
                        appConfig.onboardingCompleted = true
                        appConfig.isFirstLaunch = false
                        appConfig.saveConfiguration()
                        isPresented = false
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 32)
        }
        .frame(width: 480, height: 400)
        .background(.regularMaterial)
    }
    
    // MARK: - Helpers
    private func pinFolder(for dir: FileManager.SearchPathDirectory) {
        if let url = FileManager.default.urls(for: dir, in: .userDomainMask).first,
           let bookmark = BookmarkStore.shared.createBookmark(for: url) {
            let item = QuickItem(displayName: url.lastPathComponent, bookmarkData: bookmark, resolvedURL: url)
            _ = appConfig.addItem(item)
            appConfig.saveConfiguration()
        }
    }
    
    private func chooseAndPinFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose Folder"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url,
           let bookmark = BookmarkStore.shared.createBookmark(for: url) {
            let item = QuickItem(displayName: url.lastPathComponent, bookmarkData: bookmark, resolvedURL: url)
            _ = appConfig.addItem(item)
            appConfig.saveConfiguration()
        }
    }
}