import SwiftUI

struct RebindPrompt: View {
    let candidates: [RebindCandidate]
    let auto: (URL, Double)?
    var confirm: (URL) -> Void
    var chooseDifferent: () -> Void
    var cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let auto = auto {
                Button(action: { confirm(auto.0) }) {
                    HStack {
                        Image(systemName: "link")
                        Text("Rebind to \(auto.0.path) (Score \(String(format: "%.2f", auto.1)))")
                    }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel("Rebind to likely match")
                .accessibilityHint("Confirms the suggested folder")
            }

            if !candidates.isEmpty {
                Text("Other matches").font(.caption).foregroundStyle(.secondary)
                ForEach(candidates, id: \.url) { c in
                    Button(action: { confirm(c.url) }) {
                        HStack {
                            Image(systemName: "folder")
                            VStack(alignment: .leading) {
                                Text(c.url.lastPathComponent)
                                Text(c.url.path).font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(String(format: "%.2f", c.score))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.bordered)
                }
            }

            HStack {
                Button("Choose different folder…", action: chooseDifferent)
                Spacer()
                Button("Cancel", action: cancel)
            }
        }
        .padding(16)
        .frame(width: 520)
    }
}