import SwiftUI
import AppKit

struct AppSearchField: NSViewRepresentable {
    @Binding var text: String
    private static weak var lastInstance: NSSearchField?

    init(text: Binding<String>) {
        self._text = text
    }

    func makeNSView(context: Context) -> NSSearchField {
        let search = NSSearchField(string: text)
        search.sendsSearchStringImmediately = true
        search.placeholderString = "Search"
        search.delegate = context.coordinator
        search.target = context.coordinator
        search.action = #selector(Coordinator.onSubmit)
        AppSearchField.lastInstance = search
        NotificationCenter.default.addObserver(forName: .focusSearch, object: nil, queue: .main) { _ in
            NSApp.activate(ignoringOtherApps: true)
            search.window?.makeFirstResponder(search)
        }
        return search
    }

    func updateNSView(_ nsView: NSSearchField, context: Context) {
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        @Binding var text: String
        init(text: Binding<String>) { self._text = text }

        func controlTextDidChange(_ obj: Notification) {
            if let field = obj.object as? NSSearchField {
                self.text = field.stringValue
            }
        }

        @objc func onSubmit() {
            // When Enter pressed in search, focus grid
            NotificationCenter.default.post(name: .focusGrid, object: nil)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            // Escape clears, then focus grid
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                self.text = ""
                NotificationCenter.default.post(name: .focusGrid, object: nil)
                return true
            }
            return false
        }
    }

    static func focus() {
        NSApp.activate(ignoringOtherApps: true)
        AppSearchField.lastInstance?.window?.makeFirstResponder(AppSearchField.lastInstance)
    }
}