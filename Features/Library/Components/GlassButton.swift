// Component Glass Button: a 44 point circular Liquid Glass button with one icon.
import SwiftUI

struct GlassIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(AppStyle.inkPrimary)
            .frame(width: AppStyle.Size.glassButton, height: AppStyle.Size.glassButton)
            .contentShape(.circle)
            .glassEffect(.regular.interactive(), in: .circle)
    }
}

struct GlassButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            GlassIcon(symbol: symbol)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct RowChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(AppStyle.inkPrimary)
            .opacity(0.5)
            .frame(width: 18, height: 18)
            .accessibilityHidden(true)
    }
}
