import SwiftUI

public struct Kbd: View {
    let key: String
    public init(_ key: String) { self.key = key }
    public var body: some View {
        Text(key)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(.thickMaterial, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary, lineWidth: 1))
            .accessibilityHidden(true)
    }
}