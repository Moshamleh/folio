import Foundation
import CoreSpotlight
import UniformTypeIdentifiers
import AppKit

final class SpotlightIndexer {
    static let shared = SpotlightIndexer()
    private let index = CSSearchableIndex.default()

    // Simple debounce for full reindex
    private var reindexWork: DispatchWorkItem?
    private let debounceInterval: TimeInterval = 0.3
    private var isEnabled = false

    private init() {}

    func enable() {
        guard !isEnabled else { return }
        isEnabled = true
        AppLog.info("SpotlightIndexer: enabling observers")
        // Observe Spotlight apply-change notifications
        NotificationCenter.default.addObserver(forName: .spotlightApplyChange, object: nil, queue: .main) { [weak self] note in
            guard let self else { return }
            let actionStr = (note.userInfo?["action"] as? String) ?? "update"
            let action: ChangeAction = (actionStr == "add" ? .add : actionStr == "remove" ? .remove : .update)
            if let pin = note.object as? QuickItem {
                self.applyChange(pin, action: action)
            } else if let rec = note.object as? RecentEntry {
                self.applyChange(rec, action: action)
            }
        }
        
        // Observe one-shot reindex trigger
        NotificationCenter.default.addObserver(forName: .performSpotlightReindex, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.indexPins(AppConfig.shared.pinnedShortcuts)
            self.indexRecents(AppConfig.shared.recents)
        }
    }

    // MARK: - Public API

    func indexPins(_ pins: [QuickItem]) {
        scheduleReindex {
            let items = pins.compactMap { self.searchableItem(forPin: $0) }
            self.index.indexSearchableItems(items) { err in
                if let err = err { AppLog.error("Spotlight index pins failed: \(err.localizedDescription)") }
            }
        }
    }

    func indexRecents(_ recents: [RecentEntry]) {
        scheduleReindex {
            let items = recents.compactMap { self.searchableItem(forRecent: $0) }
            self.index.indexSearchableItems(items) { err in
                if let err = err { AppLog.error("Spotlight index recents failed: \(err.localizedDescription)") }
            }
        }
    }

    enum ChangeAction { case add, update, remove }

    func applyChange(_ item: Any, action: ChangeAction) {
        switch action {
        case .add, .update:
            if let pin = item as? QuickItem, let searchable = searchableItem(forPin: pin) {
                index.indexSearchableItems([searchable], completionHandler: nil)
            } else if let rec = item as? RecentEntry, let searchable = searchableItem(forRecent: rec) {
                index.indexSearchableItems([searchable], completionHandler: nil)
            }
        case .remove:
            if let pin = item as? QuickItem {
                index.deleteSearchableItems(withIdentifiers: [identifierForPin(pin)])
            } else if let rec = item as? RecentEntry {
                index.deleteSearchableItems(withIdentifiers: [identifierForRecent(rec)])
            }
        }
    }

    // MARK: - Builders

    private func searchableItem(forPin pin: QuickItem) -> CSSearchableItem? {
        guard let url = BookmarkStore.shared.url(for: pin) else { return nil }
        let id = identifierForPin(pin)
        let attr = attributes(name: pin.effectiveDisplayName, url: url, isFolder: url.hasDirectoryPath)
        return CSSearchableItem(uniqueIdentifier: id, domainIdentifier: "pins", attributeSet: attr)
    }

    private func searchableItem(forRecent recent: RecentEntry) -> CSSearchableItem? {
        guard let url = withSecurityScope(bookmark: recent.bookmarkData, operation: { $0 }) else { return nil }
        let id = identifierForRecent(recent)
        let attr = attributes(name: recent.displayName, url: url, isFolder: recent.kind == .folder)
        return CSSearchableItem(uniqueIdentifier: id, domainIdentifier: "recents", attributeSet: attr)
    }

    private func attributes(name: String, url: URL, isFolder: Bool) -> CSSearchableItemAttributeSet {
        let type: UTType = isFolder ? .folder : .data
        let set = CSSearchableItemAttributeSet(contentType: type)
        set.title = "QuickFolder — \(name)"
        set.displayName = name
        set.contentURL = url
        set.kind = "QuickFolder Item"
        // Hint: you can add keywords later
        return set
    }

    private func identifierForPin(_ pin: QuickItem) -> String {
        // Stable identifier: prefix + item.id UUID
        return "pin-\(pin.id.uuidString)"
    }

    private func identifierForRecent(_ r: RecentEntry) -> String {
        return "recent-\(r.id.uuidString)"
    }

    // MARK: - Debounced full reindex

    private func scheduleReindex(_ block: @escaping () -> Void) {
        reindexWork?.cancel()
        let work = DispatchWorkItem(block: block)
        reindexWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + debounceInterval, execute: work)
    }
}