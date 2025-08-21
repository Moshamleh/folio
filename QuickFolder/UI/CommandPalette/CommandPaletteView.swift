import SwiftUI
import OSLog
import CoreSpotlight
import AppKit

// Inline VM + helpers to minimize project diffs and avoid .xcodeproj changes
final class CommandPaletteViewModel: ObservableObject {
    @Published var query: String = ""
    @Published var spotlightResults: [URL] = []
    @Published var moveCommands: [MoveToPinCommand] = []

    func rebuildMoveCommands(pins: [URL]) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let shouldShow = q.contains("move") || StagingQueue.shared.hasFiles
        guard shouldShow, !pins.isEmpty else { moveCommands = []; return }
        let filterTerm = q.replacingOccurrences(of: "move", with: "").trimmingCharacters(in: .whitespaces)
        let items = pins
            .map { MoveToPinCommand(pinURL: $0) }
            .sorted { $0.pinURL.lastPathComponent.localizedCaseInsensitiveCompare($1.pinURL.lastPathComponent) == .orderedAscending }
            .filter { filterTerm.isEmpty ? true : $0.pinURL.lastPathComponent.localizedCaseInsensitiveContains(filterTerm) }
        moveCommands = Array(items.prefix(12))
    }
}

struct MoveToPinCommand: Identifiable, Hashable {
    let id = UUID()
    let pinURL: URL
}

enum PinsProvider {
    static func pinURLs() -> [URL] {
        let app = AppConfig.shared
        let pins: [QuickItem] = app.pinnedShortcuts
        var urls: [URL] = []
        urls.reserveCapacity(pins.count)
        for pin in pins {
            if let url = pin.lastResolvedURL ?? BookmarkStore.shared.resolveBookmark(pin.bookmarkData) {
                urls.append(url)
            }
        }
        return urls
    }
}

final class StagingQueue {
    static let shared = StagingQueue()
    var files: [URL] { [] }
    var hasFiles: Bool { false }
}

// Temporary inline implementation until SpotlightSearchService.swift is added to project
final class LocalSpotlightSearch {
    static let shared = LocalSpotlightSearch()
    private var currentQuery: CSSearchQuery?
    
    private init() {}

    func searchFolders(matching userText: String, limit: Int = 10, handler: @escaping ([URL]) -> Void) {
        cancel()
        let q = userText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { handler([]); return }

        // Folder-only query; case-insensitive prefix match on display name
        let predicate = "(kMDItemContentType == 'public.folder') && (kMDItemDisplayName ==[c] '\(q)*')"
        let attrs = ["kMDItemDisplayName", "kMDItemPath"]
        let queryContext = CSSearchQueryContext()
        queryContext.fetchAttributes = attrs
        let query = CSSearchQuery(queryString: predicate, queryContext: queryContext)

        var results: [URL] = []
        query.foundItemsHandler = { items in
            for item in items {
                if let path = item.value(forKey: "kMDItemPath") as? String {
                    results.append(URL(fileURLWithPath: path))
                }
            }
        }
        query.completionHandler = { _ in
            handler(Array(results.prefix(limit)))
        }

        currentQuery = query
        query.start()
    }

    func cancel() { currentQuery?.cancel(); currentQuery = nil }
}

struct CommandPaletteView: View {
    var onClose: () -> Void
    @FocusState private var focused: Bool

    // ViewModel for palette state
    @StateObject private var vm = CommandPaletteViewModel()

    @State private var text: String = ""
    @State private var spotlight: [URL] = []
    @State private var debounceWorkItem: DispatchWorkItem?
    @State private var firstFrameEmitted = false

    @Environment(\.undoManager) private var undoManager

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Type a command…", text: $text)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onChange(of: text) { newVal in
                    vm.query = newVal
                    vm.rebuildMoveCommands(pins: PinsProvider.pinURLs())

                    // Debounce 120ms, cancel in-flight queries
                    debounceWorkItem?.cancel()
                    LocalSpotlightSearch.shared.cancel()
                    let work = DispatchWorkItem { [newVal] in
                        LocalSpotlightSearch.shared.searchFolders(matching: newVal) { urls in
                            DispatchQueue.main.async {
                                self.spotlight = urls
                                self.vm.spotlightResults = urls
                            }
                        }
                    }
                    debounceWorkItem = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
                }
                .onAppear {
                    // First frame marker
                    if !firstFrameEmitted {
                        os_signpost(.event, log: PerfMarks.log, name: "PaletteFirstFrame")
                        firstFrameEmitted = true
                    }
                    // Focus input and end perf if harness enabled
                    DispatchQueue.main.async {
                        focused = true
                        PerfHarness.cmdPaletteOpenEnd()
                    }
                    // Initial build of move commands
                    vm.rebuildMoveCommands(pins: PinsProvider.pinURLs())
                }
                .onExitCommand(perform: onClose)

            if !spotlight.isEmpty {
                Divider()
                Text("Spotlight")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(spotlight, id: \.self) { url in
                    HStack {
                        Image(systemName: "magnifyingglass")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(url.lastPathComponent)
                            Text(url.path).font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                        onClose()
                    }
                }
            }

            // Move to Pin section below Spotlight
            if !vm.moveCommands.isEmpty {
                Divider()
                Text("Move to Pin")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(vm.moveCommands) { cmd in
                    HStack(spacing: 10) {
                        Image(systemName: "tray.and.arrow.down")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Move to Pin → \(cmd.pinURL.lastPathComponent)")
                            Text(cmd.pinURL.path).font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { performMove(to: cmd.pinURL) }
                    .accessibilityLabel("Move to pin \(cmd.pinURL.lastPathComponent)")
                    .accessibilityHint("Select to move files to this pinned folder")
                }
            }
        }
        .padding(14)
        .frame(width: 600, height: 280)
        .onDisappear { LocalSpotlightSearch.shared.cancel() }
    }

    private func performMove(to pin: URL) {
        let staged = StagingQueue.shared.files
        // Use FileMoveService+NSOpenPanel for consistency with app services
        let files: [URL]
        if staged.isEmpty {
            let p = NSOpenPanel()
            p.allowsMultipleSelection = true
            p.canChooseFiles = true
            p.canChooseDirectories = false
            files = (p.runModal() == .OK) ? p.urls : []
        } else {
            files = staged
        }
        guard files.isEmpty == false else { return } // keep palette open on cancel

        // Perform move using FileMoveService to leverage collision handling + undo
        FileMoveService.shared.moveFiles(from: files, to: pin) { _ in
            // consider success if at least one succeeded; keep minimal diff: close on any success
            onClose()
        }
    }
}