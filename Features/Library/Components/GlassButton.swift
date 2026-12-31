// Component Glass Button: a 44 point circular Liquid Glass button with one icon.
import SwiftUI

struct GlassIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(AppStyle.font(.headline))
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
    var color = AppStyle.inkPrimary

    var body: some View {
        Image(systemName: "chevron.right")
            .font(AppStyle.font(.footnote).weight(.semibold))
            .foregroundStyle(color)
            .opacity(0.5)
            .frame(width: AppStyle.Size.smallIcon, height: AppStyle.Size.smallIcon)
            .accessibilityHidden(true)
    }
}
