import SwiftUI
import AppKit

// v0.2.1 Review matches sheet for manual ZSRP decisions
struct ReviewMatchesSheet: View {
    let item: QuickItem
    let candidates: [RebindCandidate]
    let onChoose: (URL) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Int? = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Relocate “\(item.displayName)”").font(.title3.bold())
            Text("Pick the best local match").foregroundStyle(.secondary)

            List(selection: $selection) {
                ForEach(candidates.indices, id: \.self) { i in
                    let c = candidates[i]
                    CandidateRow(index: i, candidate: c) {
                        onChoose(c.url); dismiss()
                    }
                    .accessibilityLabel("Candidate \(i + 1), score \(String(format: "%.2f", c.score))")
                    .tag(i as Int?)
                }
            }
            .listStyle(.inset)
            .frame(minHeight: 220)
            .onAppear { if selection == nil { selection = candidates.isEmpty ? nil : 0 } }
            .onChange(of: selection) { _ in NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
            .accessibilityLabel("Candidate matches list")

            HStack {
                Button("Choose different…") { chooseDifferent() }
                    .keyboardShortcut("o", modifiers: [.command])
                Spacer()
                Button("Reveal") { revealSelected() }
                    .keyboardShortcut("r", modifiers: [.command])
                    .accessibilityLabel(selectedURL != nil ? "Reveal \(selectedURL!.lastPathComponent) in Finder" : "Reveal in Finder")
                    .accessibilityHint("Opens the folder in Finder")
                    .disabled(selectedURL == nil)
                Button("Choose") {
                    if let u = selectedURL {
                        onChoose(u)
                        // Subtle confirm haptic; sound optional
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                        // NSSound(named: NSSound.Name("Pop"))?.play()
                        dismiss()
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(selectedURL == nil)
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .frame(minWidth: 560, minHeight: 340)
        .padding(16)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in }
    }



    private var selectedURL: URL? {
        guard let i = selection, candidates.indices.contains(i) else { return nil }
        return candidates[i].url
    }

    private func revealSelected() {
        if let u = selectedURL { NSWorkspace.shared.activateFileViewerSelecting([u]) }
    }

    private func chooseDifferent() {
        if let url = NSOpenPanel.pickDirectory() { onChoose(url); dismiss() }
    }
}

private struct CandidateRow: View {
    let index: Int
    let candidate: RebindCandidate
    var onChoose: () -> Void
    @State private var showWhy: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: "folder")
                    .imageScale(.large)
                VStack(alignment: .leading, spacing: 2) {
                    Text(candidate.url.lastPathComponent)
                    Text(candidate.url.path)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                Text(String(format: "%.2f", candidate.score))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Choose") { onChoose() }
            }
            DisclosureGroup(isExpanded: $showWhy) {
                if let b = candidate.breakdown {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Path segments: matched \(b.segmentsMatched)")
                        Text("File types similarity: \(format(b.extSimilarity))")
                        Text("Size quantiles similarity: \(format(b.sizeQuantiles))")
                        Text("Active hours overlap: \(format(b.hourCorrelation))")
                        Text("Pin name boost: \(b.nameHint ? "Yes" : "No")")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                } else {
                    Text("No breakdown available").font(.caption).foregroundStyle(.secondary)
                }
            } label: {
                Text("Why this match?").font(.caption)
            }
        }
        .padding(.vertical, 4)
    }

    private func format(_ x: Double) -> String { String(format: "%.2f", x) }
}

// Bridge type to drive List(selection:) with optional Int
private struct Selection<T: Hashable>: Hashable, Identifiable { var id: T? { selection }; var selection: T? }

extension NSOpenPanel {
    static func pickDirectory() -> URL? {
        let p = NSOpenPanel()
        p.title = "Choose Folder"
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.allowsMultipleSelection = false
        return p.runModal() == .OK ? p.url : nil
    }
}