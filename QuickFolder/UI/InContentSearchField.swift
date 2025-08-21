import SwiftUI
import AppKit

struct InContentSearchField: View {
    @Binding var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        ZStack(alignment: .leading) {
            if text.isEmpty {
                Text("Search files and folders")
                    .foregroundColor(.secondary)
            }
            TextField("", text: $text)
                .textFieldStyle(.plain)
                .focused($isFocused)
                .onSubmit {
                    NotificationCenter.default.post(name: .focusGrid, object: nil)
                }
                .onExitCommand {
                    // Esc clears then focuses grid
                    text = ""
                    NotificationCenter.default.post(name: .focusGrid, object: nil)
                }
                .onReceive(NotificationCenter.default.publisher(for: .focusSearch)) { _ in
                    NSApp.activate(ignoringOtherApps: true)
                    isFocused = true
                }
        }
        .frame(minWidth: 180)
        .scaleEffect(isFocused ? 1.02 : 1.0)
        .opacity(isFocused ? 1.0 : 0.96)
        .animation(.easeInOut(duration: 0.12), value: isFocused)
        .overlay(
            Group {
                if !text.isEmpty {
                    HStack {
                        Spacer()
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.12)) {
                                text = ""
                                NotificationCenter.default.post(name: .focusGrid, object: nil)
                            }
                        }) {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                        .transition(.opacity)
                    }
                }
            }
        )
    }
}