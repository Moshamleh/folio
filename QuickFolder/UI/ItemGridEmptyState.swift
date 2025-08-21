import SwiftUI

struct ItemGridEmptyState: View {
    var body: some View {
        VStack(spacing: 10) {
            Text("Nothing pinned yet")
                .font(.headline)
            HStack(spacing: 8) { Kbd("⌘"); Kbd("K") }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Press Command K to search or type a command")
            Text("Press ⌘K to search or type a command")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 16)
    }
}



#Preview {
    ItemGridEmptyState()
        .frame(width: 300, height: 200)
        .padding()
}