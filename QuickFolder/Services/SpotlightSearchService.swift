import AppKit
import CoreSpotlight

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
        let query = CSSearchQuery(queryString: predicate, attributes: attrs)

        var results: [URL] = []
        query.foundItemsHandler = { items in
            for item in items {
                if let path = item.value(forAttribute: "kMDItemPath") as? String {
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