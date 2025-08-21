import SwiftUI
import AppKit

struct WatchPreferencesView: View {
    @EnvironmentObject var appConfig: AppConfig
    @State private var showingFolderPicker = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            // Header
            VStack(alignment: .leading, spacing: 8) {
                Text("Watch Folders")
                    .font(.headline)
                
                Text("Automatically add new files from these folders to groups based on rules")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            // Watched Folders List
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Watched Folders")
                        .font(.subheadline)
                        .fontWeight(.medium)
                    
                    Spacer()
                    
                    Button("+ Add Watch…") {
                        showFolderPicker()
                    }
                    .buttonStyle(.bordered)
                }
                
                if appConfig.watchedFolders.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "folder.badge.plus")
                            .font(.title2)
                            .foregroundColor(.secondary)
                        
                        Text("No watched folders")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Text("Add folders like Downloads or Desktop to automatically organize new files")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                } else {
                    ForEach(appConfig.watchedFolders) { folder in
                        WatchedFolderRow(folder: folder)
                    }
                }
            }
            
            // Performance Note
            VStack(alignment: .leading, spacing: 4) {
                Text("Performance")
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("• Recursive watching monitors subfolders but uses more resources")
                    Text("• Files are processed ~300ms after creation to avoid incomplete downloads")
                    Text("• Temporary files (.download, .crdownload, .part) are automatically ignored")
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }
            
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 20)
    }
    
    private func showFolderPicker() {
        let openPanel = NSOpenPanel()
        openPanel.title = "Choose Folder to Watch"
        openPanel.canChooseFiles = false
        openPanel.canChooseDirectories = true
        openPanel.allowsMultipleSelection = false
        openPanel.canCreateDirectories = false
        
        openPanel.begin { response in
            guard response == .OK,
                  let url = openPanel.urls.first,
                  let bookmarkData = BookmarkStore.shared.createBookmark(for: url) else {
                return
            }
            
            let watchedFolder = WatchedFolder(
                name: url.lastPathComponent,
                folderBookmark: bookmarkData,
                isActive: true,
                recursive: true
            )
            
            DispatchQueue.main.async {
                appConfig.addWatchedFolder(watchedFolder)
            }
        }
    }
}

struct WatchedFolderRow: View {
    @EnvironmentObject var appConfig: AppConfig
    let folder: WatchedFolder
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(folder.name)
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                if let url = folder.lastResolvedURL ?? BookmarkStore.shared.resolveBookmark(folder.folderBookmark) {
                    Text(url.path)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text("Path not accessible")
                        .font(.caption)
                        .foregroundColor(.red)
                }
            }
            
            Spacer()
            
            VStack(alignment: .trailing, spacing: 4) {
                Toggle("Active", isOn: .constant(folder.isActive))
                    .toggleStyle(.switch)
                    .scaleEffect(0.8)
                    .onChange(of: folder.isActive) { newValue in
                        var updatedFolder = folder
                        updatedFolder.isActive = newValue
                        appConfig.updateWatchedFolder(updatedFolder)
                        WatchFoldersManager.shared.restartWatching()
                    }
                
                Toggle("Recursive", isOn: .constant(folder.recursive))
                    .toggleStyle(.switch)
                    .scaleEffect(0.8)
                    .onChange(of: folder.recursive) { newValue in
                        var updatedFolder = folder
                        updatedFolder.recursive = newValue
                        appConfig.updateWatchedFolder(updatedFolder)
                        WatchFoldersManager.shared.restartWatching()
                    }
            }
            
            Button {
                appConfig.removeWatchedFolder(folder)
            } label: {
                Image(systemName: "trash")
                    .foregroundColor(.red)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(Color.gray.opacity(0.1))
        .cornerRadius(8)
    }
}

#Preview {
    WatchPreferencesView()
        .environmentObject(AppConfig.shared)
        .frame(width: 500, height: 400)
}