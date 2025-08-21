import AppKit

final class FolderTaggingService {
    static let shared = FolderTaggingService()
    private let q = DispatchQueue(label: "folio.tags", qos: .userInitiated)

    func readFinderTags(for url: URL) -> [String] {
        (try? url.resourceValues(forKeys: [.tagNamesKey]).tagNames) ?? []
    }

    /// Replace any existing Finder color tag with the given one (or clear if nil). Preserves non-color tags.
    func setFinderColorTag(for url: URL, to colorName: String?, undoManager: UndoManager?) {
        q.async {
            var values = (try? url.resourceValues(forKeys: [.tagNamesKey])) ?? URLResourceValues()
            var tags = values.tagNames ?? []

            let prevTags = tags
            // Remove any existing color tag
            tags.removeAll { FinderColorTag(rawValue: $0) != nil }
            // Add new color (if any)
            if let colorName { tags.append(colorName) }

            // Write back
            do {
                try (url as NSURL).setResourceValue(tags, forKey: .tagNamesKey)
                DispatchQueue.main.async {
                    undoManager?.registerUndo(withTarget: self) { svc in
                        svc.restoreTags(for: url, previous: prevTags, undoManager: undoManager)
                    }
                    undoManager?.setActionName(colorName != nil ? "Set Folder Color" : "Clear Folder Color")
                    NotificationCenter.default.post(name: .finderTagsDidChange, object: url)
                }
            } catch {
                // Optional: log error
                AppLog.error("Failed setting Finder tags: \(error.localizedDescription)")
            }
        }
    }

    private func restoreTags(for url: URL, previous: [String], undoManager: UndoManager?) {
        q.async {
            do {
                try (url as NSURL).setResourceValue(previous, forKey: .tagNamesKey)
                DispatchQueue.main.async {
                    undoManager?.registerUndo(withTarget: self) { svc in
                        // redo back to the color we overwrote; minimal support
                        let color = previous.first(where: { FinderColorTag(rawValue: $0) != nil })
                        svc.setFinderColorTag(for: url, to: color, undoManager: undoManager)
                    }
                    undoManager?.setActionName("Undo Folder Color")
                    NotificationCenter.default.post(name: .finderTagsDidChange, object: url)
                }
            } catch {
                AppLog.error("Failed restoring Finder tags: \(error.localizedDescription)")
            }
        }
    }
}

extension Notification.Name {
    static let finderTagsDidChange = Notification.Name("finderTagsDidChange")
}