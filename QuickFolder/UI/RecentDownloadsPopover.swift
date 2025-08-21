import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct DownloadItem: Identifiable {
    let id = UUID()
    let url: URL
    let name: String
    let modificationDate: Date
    let icon: NSImage?
    
    init(url: URL) {
        self.url = url
        self.name = url.lastPathComponent
        
        // Get modification date
        do {
            let resourceValues = try url.resourceValues(forKeys: [.contentModificationDateKey, .creationDateKey])
            self.modificationDate = resourceValues.contentModificationDate ?? resourceValues.creationDate ?? Date.distantPast
        } catch {
            self.modificationDate = Date.distantPast
        }
        
        // Get icon
        self.icon = NSWorkspace.shared.icon(forFile: url.path)
    }
}

struct RecentDownloadsPopover: View {
    @EnvironmentObject var appConfig: AppConfig
    @State private var downloadItems: [DownloadItem] = []
    @State private var isLoading = true
    @State private var showingFolderPicker = false
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Recent Downloads")
                    .font(.headline)
                    .foregroundColor(.primary)
                
                Spacer()
                
                if appConfig.downloadsBookmark != nil {
                    Button {
                        refreshDownloads()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.plain)
                    .help("Refresh")
                    .accessibilityLabel("Refresh recent downloads")
                    .accessibilityHint("Reloads the list of recent files")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 8)
            
            Divider()
            
            // Content
            if appConfig.downloadsBookmark == nil {
                // No downloads folder set
                VStack(spacing: 12) {
                    Image(systemName: "folder.badge.questionmark")
                        .font(.system(size: 32))
                        .foregroundColor(.secondary)
                    
                    Text("No Downloads Folder")
                        .font(.headline)
                        .foregroundColor(.primary)
                    
                    Text("Choose your Downloads folder to see recent files")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                    
                    Button("Pick Downloads…") {
                        showingFolderPicker = true
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel("Pick Downloads folder")
                    .accessibilityHint("Choose your Downloads folder to allow access")
                }
                .padding(20)
                .frame(width: 280, height: 200)
            } else if isLoading {
                // Loading state
                VStack(spacing: 12) {
                    ProgressView()
                        .scaleEffect(0.8)
                    
                    Text("Loading recent files…")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(20)
                .frame(width: 280, height: 200)
            } else if downloadItems.isEmpty {
                // No files found
                VStack(spacing: 12) {
                    Image(systemName: "doc.badge.clock")
                        .font(.system(size: 32))
                        .foregroundColor(.secondary)
                    
                    Text("No Recent Files")
                        .font(.headline)
                        .foregroundColor(.primary)
                    
                    Text("No files found in Downloads folder")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(20)
                .frame(width: 280, height: 200)
            } else {
                // File list
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(downloadItems) { item in
                            downloadItemRow(item)
                            
                            if item.id != downloadItems.last?.id {
                                Divider()
                                    .padding(.leading, 44)
                            }
                        }
                    }
                }
                .frame(width: 280, height: min(300, max(120, CGFloat(downloadItems.count * 44))))
            }
            
            // Footer
            if appConfig.downloadsBookmark != nil && !downloadItems.isEmpty {
                Divider()
                
                HStack {
                    Button("Open Downloads Folder") {
                        openDownloadsFolder()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open Downloads folder")
                    .accessibilityHint("Opens the Downloads folder in Finder")
                    .foregroundColor(.accentColor)
                    
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
        }
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(8)
        .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 4)
        .onAppear {
            refreshDownloads()
        }
        .fileImporter(
            isPresented: $showingFolderPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            handleFolderSelection(result)
        }
    }
    
    @ViewBuilder
    private func downloadItemRow(_ item: DownloadItem) -> some View {
        HStack(spacing: 12) {
            // Icon
            if let icon = item.icon {
                Image(nsImage: icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 24, height: 24)
            } else {
                Image(systemName: "doc")
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
                    .frame(width: 24, height: 24)
            }
            
            // File info
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.system(size: 13))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                
                Text(RelativeDateTimeFormatter().localizedString(for: item.modificationDate, relativeTo: Date()))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Actions
            HStack(spacing: 8) {
                Button("Open") {
                    openFile(item.url)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundColor(.accentColor)
                
                Button("Add to Group") {
                    addToGroup(item.url)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundColor(.accentColor)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            openFile(item.url)
        }
    }
    
    private func refreshDownloads() {
        guard let bookmark = appConfig.downloadsBookmark else {
            isLoading = false
            return
        }
        
        isLoading = true
        
        DispatchQueue.global(qos: .userInitiated).async {
            let items = loadRecentDownloads(bookmark: bookmark)
            
            DispatchQueue.main.async {
                self.downloadItems = items
                self.isLoading = false
            }
        }
    }
    
    private func loadRecentDownloads(bookmark: Data) -> [DownloadItem] {
        return SecurityScope.withSecurityScope(bookmark: bookmark, operation: { downloadsURL in
            guard let enumerator = FileManager.default.enumerator(
                at: downloadsURL,
                includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey, .creationDateKey],
                options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
            ) else {
                return []
            }
            
            var items: [DownloadItem] = []
            
            for case let fileURL as URL in enumerator {
                do {
                    let resourceValues = try fileURL.resourceValues(forKeys: [.isRegularFileKey])
                    
                    // Only include regular files (not folders)
                    if resourceValues.isRegularFile == true {
                        let item = DownloadItem(url: fileURL)
                        items.append(item)
                    }
                } catch {
                    continue
                }
            }
            
            // Sort by modification date (newest first) and take first 15
            return items
                .sorted { $0.modificationDate > $1.modificationDate }
                .prefix(15)
                .map { $0 }
        }) ?? []
    }
    
    private func handleFolderSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            
            // Create security-scoped bookmark
            if let bookmark = BookmarkStore.shared.createBookmark(for: url) {
                appConfig.downloadsBookmark = bookmark
                appConfig.saveConfiguration()
                refreshDownloads()
            }
            
        case .failure(let error):
            AppLog.error("Failed to select Downloads folder: \(error.localizedDescription)")
        }
    }
    
    private func openFile(_ url: URL) {
        // Ensure we are inside the Downloads folder security scope when opening files
        if let bookmark = appConfig.downloadsBookmark {
            _ = SecurityScope.withSecurityScope(bookmark: bookmark, operation: { _ in
                FileOpenRouter.open(url)
            })
        } else {
            FileOpenRouter.open(url)
        }
    }
    
    private func addToGroup(_ url: URL) {
        // Create QuickItem from URL
        guard let bookmark = BookmarkStore.shared.createBookmark(for: url) else {
            return
        }
        
        let item = QuickItem(
            displayName: url.lastPathComponent,
            bookmarkData: bookmark,
            resolvedURL: url
        )
        
        // Add to current group
        if let currentGroupID = appConfig.currentGroupID,
           let groupIndex = appConfig.groups.firstIndex(where: { $0.id == currentGroupID }) {
            appConfig.groups[groupIndex].items.append(item)
            appConfig.saveConfiguration()
            
            // Show toast
            NotificationCenter.default.post(
                name: NSNotification.Name("ShowToast"),
                object: nil,
                userInfo: ["message": "Added to \(appConfig.groups[groupIndex].name)"]
            )
        }
    }
    
    private func openDownloadsFolder() {
        guard let bookmark = appConfig.downloadsBookmark else { return }
        
        if let url = SecurityScope.withSecurityScope(bookmark: bookmark, operation: { $0 }) {
            FileOpenRouter.open(url)
        }
    }
}

#Preview {
    RecentDownloadsPopover()
        .environmentObject(AppConfig.shared)
}