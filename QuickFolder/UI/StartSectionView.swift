import SwiftUI
import AppKit

struct StartSectionView: View {
    @EnvironmentObject var appConfig: AppConfig

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Subtle tip when accessibility permission is missing for global hotkeys
            #if DEBUG
            if !AXIsProcessTrusted() {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.yellow)
                    Text("Enable Accessibility permission for global shortcuts")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("Open Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.link)
                }
                .padding(8)
                .background(Color.yellow.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }
            #endif
            // Quick Actions
            HStack(spacing: 8) {
                Button {
                    let panel = NSSavePanel()
                    panel.title = "New File"
                    panel.nameFieldStringValue = "Untitled.txt"
                    if panel.runModal() == .OK, let url = panel.url {
                        do {
                            try "".write(to: url, atomically: true, encoding: .utf8)
                            openURLAndTrack(url)
                            InfoHUDCenter.success("New file created", actionTitle: "Open Containing Folder", actionURL: url.deletingLastPathComponent())
                        } catch {
                            AppLog.error("Failed to create file: \(error.localizedDescription)")
                            InfoHUDCenter.error("Couldn't create file")
                        }
                    }
                } label: {
                    Label("New File", systemImage: "doc.badge.plus")
                }
                .buttonStyle(.bordered)

                Button {
                    let panel = NSSavePanel()
                    panel.title = "New Folder"
                    panel.nameFieldStringValue = "New Folder"
                    panel.canCreateDirectories = true
                    if panel.runModal() == .OK, let url = panel.url {
                        do {
                            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                            openURLAndTrack(url)
                            InfoHUDCenter.success("New folder created", actionTitle: "Open Containing Folder", actionURL: url.deletingLastPathComponent())
                        } catch {
                            AppLog.error("Failed to create folder: \(error.localizedDescription)")
                            InfoHUDCenter.error("Couldn't create folder")
                        }
                    }
                } label: {
                    Label("New Folder", systemImage: "folder.badge.plus")
                }
                .buttonStyle(.bordered)

                Button {
                    let panel = NSOpenPanel()
                    panel.allowsMultipleSelection = true
                    panel.canChooseFiles = true
                    panel.canChooseDirectories = true
                    if panel.runModal() == .OK {
                        panel.urls.forEach { url in
                            openURLAndTrack(url)
                            InfoHUDCenter.success("Opened", actionTitle: "Reveal in Finder", actionURL: url)
                        }
                    }
                } label: {
                    Label("Open…", systemImage: "arrow.up.doc")
                }
                .buttonStyle(.bordered)

                Button {
                    if let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
                        NSWorkspace.shared.activateFileViewerSelecting([downloads])
                    }
                } label: {
                    Label("Reveal Downloads", systemImage: "arrow.down.circle")
                }
                .buttonStyle(.bordered)

                Button {
                    if let url = AppConfig.shared.downloadsBookmark.flatMap(BookmarkStore.shared.resolveBookmark) ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                } label: {
                    Label("Show in Finder", systemImage: "folder")
                }
                .buttonStyle(.bordered)

                Spacer()
            }

            // Recents chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(appConfig.recents.sorted { $0.lastOpenedAt > $1.lastOpenedAt }) { entry in
                        HStack(spacing: 6) {
                            Image(systemName: entry.kind == .folder ? "folder" : "doc")
                                .foregroundColor(.secondary)
                            Text(entry.displayName)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Button {
                                appConfig.removeRecent(id: entry.id)
                            } label: {
                                Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule())
                        .onTapGesture {
                            openRecentEntry(entry)
                        }
                    }
                }
            }
            .frame(height: 34)
        }
    }

    private func openURLAndTrack(_ url: URL) {
        FileOpenRouter.open(url)
        let kind: RecentEntry.Kind = url.hasDirectoryPath ? .folder : .file
        if let b = BookmarkStore.shared.createBookmark(for: url) {
            AppConfig.shared.upsertRecent(url: url, kind: kind, bookmark: b)
        }
    }

    private func openRecentEntry(_ entry: RecentEntry) {
        _ = withSecurityScope(bookmark: entry.bookmarkData) { url in
            FileOpenRouter.open(url)
            if let b = BookmarkStore.shared.createBookmark(for: url) {
                AppConfig.shared.upsertRecent(url: url, kind: entry.kind, bookmark: b)
            }
        }
    }
}