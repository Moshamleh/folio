import SwiftUI

struct GroupSelectorView: View {
    @EnvironmentObject var appConfig: AppConfig
    
    var body: some View {
        HStack(spacing: 8) {
            ForEach(appConfig.groups) { group in
                Button {
                    appConfig.currentGroupID = group.id
                } label: {
                    HStack(spacing: 4) {
                        Text(group.name)
                            .font(.caption)
                            .fontWeight(.medium)
                        
                        if !group.items.isEmpty {
                            Text("\(group.items.count)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(.secondary.opacity(0.15), in: Capsule())
                        }
                    }
                    .foregroundColor(isSelected(group) ? .white : .primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        isSelected(group) ? Color.accentColor : Color.clear,
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .help("Switch to \(group.name) group")
            }
            
            Spacer()
        }
    }
    
    private func isSelected(_ group: Group) -> Bool {
        return appConfig.currentGroupID == group.id
    }
}

#Preview {
    GroupSelectorView()
        .environmentObject(AppConfig.shared)
        .padding()
}