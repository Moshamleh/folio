import SwiftUI
import AppKit

struct SmartPinSuggestionsView: View {
    @EnvironmentObject var appConfig: AppConfig
    
    private var suggestions: [(title: String, url: URL)] {
        // Fixed order: Desktop, Documents, Downloads, Pictures
        let fm = FileManager.default
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL
        let ordered: [(String, FileManager.SearchPathDirectory)] = [
            ("Desktop", .desktopDirectory),
            ("Documents", .documentDirectory),
            ("Downloads", .downloadsDirectory),
            ("Pictures", .picturesDirectory)
        ]
        let resolved: [(String, URL)] = ordered.compactMap { name, dir in
            guard let url = fm.urls(for: dir, in: .userDomainMask).first?.standardizedFileURL else { return nil }
            guard url.path.hasPrefix(home.path) else { return nil }
            guard fm.fileExists(atPath: url.path) else { return nil }
            return (name, url)
        }
        let pinnedPaths: Set<String> = Set(appConfig.items.compactMap { item in
            BookmarkStore.shared.resolveBookmark(item.bookmarkData)?.standardizedFileURL.path
        })
        return resolved.filter { _, url in !pinnedPaths.contains(url.path) }
    }
    
    var body: some View {
        if appConfig.items.count < 16 && !appConfig.smartSuggestionsDismissed {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("Suggestions")
                        .font(.headline)
                    Text("One-tap to add a Pin. Never auto-pins.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("Dismiss") {
                        appConfig.smartSuggestionsDismissed = true
                        appConfig.saveConfiguration()
                    }
                    .buttonStyle(.bordered)
                }
                HStack(spacing: 8) {
                    ForEach(Array(suggestions.enumerated()), id: \.offset) { _, entry in
                        SuggestionPill(title: entry.title) {
                            let url = entry.url
                            if let bookmark = BookmarkStore.shared.createBookmark(for: url) {
                                let item = QuickItem(displayName: entry.title, bookmarkData: bookmark, resolvedURL: url)
                                if appConfig.addItem(item) {
                                    InfoHUDCenter.success("Pinned \(entry.title)")
                                } else {
                                    InfoHUDCenter.info("Already pinned or limit reached")
                                }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

private struct SuggestionPill: View {
    let title: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "plus.circle.fill").foregroundColor(.green)
                Text(title)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.regularMaterial, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}