import Foundation
import SwiftUI

final class CommandPaletteViewModel: ObservableObject {
    // Existing external states that view mirrors into this VM
    @Published var query: String = ""
    @Published var spotlightResults: [URL] = []

    // New move-to-pin commands exposed to the View
    @Published var moveCommands: [MoveToPinCommand] = []

    func rebuildMoveCommands(pins: [URL]) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let shouldShow = q.contains("move") || StagingQueue.shared.hasFiles
        guard shouldShow, !pins.isEmpty else { moveCommands = []; return }

        // Lightweight filter: remove the word "move" and filter by remaining term
        let filterTerm = q.replacingOccurrences(of: "move", with: "")
            .trimmingCharacters(in: .whitespaces)

        let items = pins
            .map { MoveToPinCommand(pinURL: $0) }
            .sorted { lhs, rhs in
                lhs.pinURL.lastPathComponent.localizedCaseInsensitiveCompare(rhs.pinURL.lastPathComponent) == .orderedAscending
            }
            .filter { cmd in
                guard !filterTerm.isEmpty else { return true }
                return cmd.pinURL.lastPathComponent.localizedCaseInsensitiveContains(filterTerm)
            }
        moveCommands = Array(items.prefix(12))
    }
}

struct MoveToPinCommand: Identifiable, Hashable {
    let id = UUID()
    let pinURL: URL
}