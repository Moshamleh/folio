import SwiftUI

struct InlineProUpsell: View {
    let title: String
    let subtitle: String?
    let buttonTitle: String
    let secondaryTitle: String?
    var onPrimary: () -> Void
    var onSecondary: (() -> Void)?
    
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "crown.fill")
                .foregroundColor(.yellow)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
            Button(buttonTitle) { onPrimary() }
                .buttonStyle(.borderedProminent)
            if let secondaryTitle = secondaryTitle, let onSecondary = onSecondary {
                Button(secondaryTitle) { onSecondary() }
                    .buttonStyle(.link)
            }
        }
        .padding(10)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
    }
}

#Preview("InlineProUpsell") {
    InlineProUpsell(
        title: "Sync requires Pro",
        subtitle: "Keep shortcuts & settings in sync across your Macs.",
        buttonTitle: "Start Trial",
        secondaryTitle: "Upgrade",
        onPrimary: {},
        onSecondary: {}
    )
    .padding()
}