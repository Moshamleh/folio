import SwiftUI

struct DestinationPickerView: View {
    let destinations: [Destination]
    var onSelect: (Destination) -> Void
    var onCancel: () -> Void
    @State private var selectedIndex: Int = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Move to…").font(.headline)
            List(selection: $selectedIndex) {
                ForEach(destinations.indices, id: \.self) { idx in
                    let d = destinations[idx]
                    HStack {
                        Image(systemName: "folder").foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(d.name).font(.body)
                            Text(d.folderURL.path).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .tag(idx)
                    .contentShape(Rectangle())
                    .onTapGesture { selectedIndex = idx }
                }
            }
            .frame(width: 420, height: 280)

            HStack {
                Spacer()
                Button("Cancel") { onCancel() }
                    .keyboardShortcut(.cancelAction)
                Button("Choose") {
                    guard destinations.indices.contains(selectedIndex) else { return }
                    onSelect(destinations[selectedIndex])
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(12)
        .frame(width: 440, height: 340)
        .onAppear {
            selectedIndex = min(max(selectedIndex, 0), max(destinations.count - 1, 0))
        }
    }
}