import SwiftUI
import AppKit

struct RulesPreferencesView: View {
    @EnvironmentObject var appConfig: AppConfig
    
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            // Header
            VStack(alignment: .leading, spacing: 8) {
                Text("Auto-Organization Rules")
                    .font(.headline)
                
                Text("Rules are processed in order: Screenshots → Images → PDFs")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            // Rules List
            VStack(alignment: .leading, spacing: 12) {
                ForEach(appConfig.rules) { rule in
                    RuleRow(rule: rule)
                }
            }
            
            // Rule Explanation
            VStack(alignment: .leading, spacing: 8) {
                Text("How Rules Work")
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("• Files are matched against rules in the order shown above")
                    Text("• First matching rule wins - no further rules are checked")
                    Text("• 'Also move' physically moves files to the chosen destination")
                    Text("• Without 'Also move', only a reference is added to the group")
                    Text("• Duplicates are detected and skipped automatically")
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }
            
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 20)
    }
}

struct RuleRow: View {
    @EnvironmentObject var appConfig: AppConfig
    let rule: AutoRule
    
    @State private var showingDestinationPicker = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(rule.name)
                        .font(.subheadline)
                        .fontWeight(.medium)
                    
                    Text(rule.matchType.displayName)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    if let targetGroup = appConfig.groups.first(where: { $0.id == rule.targetGroupID }) {
                        Text("→ Group: \(targetGroup.name)")
                            .font(.caption)
                            .foregroundColor(.blue)
                    }
                }
                
                Spacer()
                
                Toggle("Enabled", isOn: .constant(rule.enabled))
                    .toggleStyle(.switch)
                    .onChange(of: rule.enabled) { newValue in
                        var updatedRule = rule
                        updatedRule.enabled = newValue
                        appConfig.updateRule(updatedRule)
                    }
            }
            
            // Also Move Section
            HStack {
                Toggle("Also move files to:", isOn: .constant(rule.alsoMove))
                    .toggleStyle(.checkbox)
                    .onChange(of: rule.alsoMove) { newValue in
                        var updatedRule = rule
                        updatedRule.alsoMove = newValue
                        if !newValue {
                            updatedRule.moveDestinationBookmark = nil
                        }
                        appConfig.updateRule(updatedRule)
                    }
                
                if rule.alsoMove {
                    Button(destinationButtonTitle) {
                        showDestinationPicker()
                    }
                    .buttonStyle(.bordered)
                    .disabled(!rule.enabled)
                } else {
                    Text("(reference only)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
            }
            
            if rule.alsoMove, let destinationURL = resolveDestination() {
                Text("Destination: \(destinationURL.path)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .background(rule.enabled ? Color.blue.opacity(0.05) : Color.gray.opacity(0.05))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(rule.enabled ? Color.blue.opacity(0.2) : Color.gray.opacity(0.2), lineWidth: 1)
        )
    }
    
    private var destinationButtonTitle: String {
        if rule.moveDestinationBookmark != nil {
            return "Change Destination…"
        } else {
            return "Choose Destination…"
        }
    }
    
    private func resolveDestination() -> URL? {
        guard let bookmarkData = rule.moveDestinationBookmark else { return nil }
        return BookmarkStore.shared.resolveBookmark(bookmarkData)
    }
    
    private func showDestinationPicker() {
        let openPanel = NSOpenPanel()
        openPanel.title = "Choose Destination for \(rule.name)"
        openPanel.canChooseFiles = false
        openPanel.canChooseDirectories = true
        openPanel.allowsMultipleSelection = false
        openPanel.canCreateDirectories = true
        
        openPanel.begin { (response: NSApplication.ModalResponse) in
            guard response == .OK,
                  let url = openPanel.urls.first,
                  let bookmarkData = BookmarkStore.shared.createBookmark(for: url) else {
                return
            }
            
            DispatchQueue.main.async {
                appConfig.setRuleMoveDestination(rule.id, bookmarkData: bookmarkData)
            }
        }
    }
}

#Preview {
    RulesPreferencesView()
        .environmentObject(AppConfig.shared)
        .frame(width: 500, height: 400)
}