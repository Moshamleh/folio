import SwiftUI
import AppKit

// Lightweight presenter to show any SwiftUI view as a sheet over the key window.
enum ReviewSheetPresenter {
    static func present<V: View>(_ view: V) {
        guard let parent = NSApp.keyWindow ?? NSApp.mainWindow else {
            // Fallback: use a simple NSPanel
            let host = NSHostingController(rootView: view)
            let win = NSWindow(contentViewController: host)
            win.styleMask = [.titled, .closable, .utilityWindow]
            win.level = .floating
            win.makeKeyAndOrderFront(nil)
            return
        }
        let controller = NSHostingController(rootView: view)
        parent.contentViewController?.presentAsSheet(controller)
    }
}

// Presenter-level, non-UI model for testability
final class ReviewSheetPresenterModel {
    let itemName: String
    let candidates: [RebindCandidate]
    var selection: Int?
    var onChoose: ((URL) -> Void)?

    init(itemName: String, candidates: [RebindCandidate], selection: Int? = nil, onChoose: ((URL) -> Void)? = nil) {
        self.itemName = itemName
        self.candidates = candidates
        self.selection = selection
        self.onChoose = onChoose
    }

    var selectedURL: URL? {
        guard let i = selection, candidates.indices.contains(i) else { return nil }
        return candidates[i].url
    }

    func chooseSelected() {
        guard let url = selectedURL else { return }
        onChoose?(url)
    }
}