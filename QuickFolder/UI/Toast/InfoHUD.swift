import SwiftUI
import AppKit

// Simple non-blocking HUD model
struct InfoHUDModel: Equatable {
    enum Kind { case success, info, error }
    let kind: Kind
    let text: String
    let actionTitle: String?
    let actionURL: URL?
    
    init(kind: Kind, text: String, actionTitle: String? = nil, actionURL: URL? = nil) {
        self.kind = kind
        self.text = text
        self.actionTitle = actionTitle
        self.actionURL = actionURL
    }
}

struct InfoHUD: View {
    let model: InfoHUDModel
    let onAction: ((URL) -> Void)?
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: iconName)
                .foregroundColor(iconColor)
            Text(model.text)
                .font(.caption)
            if let title = model.actionTitle, let url = model.actionURL {
                Button(title) { onAction?(url) }
                    .buttonStyle(.link)
                    .font(.caption)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: Capsule())
        .overlay(
            Capsule().stroke(Color.white.opacity(0.15), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.2), radius: 6, x: 0, y: 3)
    }
    
    private var iconName: String {
        switch model.kind {
        case .success: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        case .error: return "exclamationmark.triangle.fill"
        }
    }
    private var iconColor: Color {
        switch model.kind {
        case .success: return .green
        case .info: return .blue
        case .error: return .red
        }
    }
}

// Convenience posting helpers
enum InfoHUDCenter {
    static func post(_ kind: InfoHUDModel.Kind, _ text: String, actionTitle: String? = nil, actionURL: URL? = nil) {
        NotificationCenter.default.post(name: NSNotification.Name("ShowToast"), object: nil, userInfo: ["hud": InfoHUDModel(kind: kind, text: text, actionTitle: actionTitle, actionURL: actionURL)])
    }
    static func success(_ text: String) { post(.success, text) }
    static func info(_ text: String) { post(.info, text) }
    static func error(_ text: String) { post(.error, text) }
    static func success(_ text: String, actionTitle: String, actionURL: URL) { post(.success, text, actionTitle: actionTitle, actionURL: actionURL) }
}