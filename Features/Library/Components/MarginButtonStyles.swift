// Components Button/Primary and Button/Secondary as 50 point button styles.
import SwiftUI

struct PrimaryButtonStyle: ButtonStyle {
    var width: CGFloat?
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppStyle.font(.headline))
            .foregroundStyle(AppStyle.inkOnAccent)
            .lineLimit(1)
            .frame(maxWidth: width ?? .infinity)
            .frame(height: AppStyle.Size.buttonHeight)
            .background(AppStyle.accent, in: RoundedRectangle(cornerRadius: AppStyle.Radius.card))
            .opacity(configuration.isPressed || !isEnabled ? 0.6 : 1)
            .contentShape(.rect)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppStyle.font(.headline))
            .foregroundStyle(AppStyle.inkPrimary)
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .frame(height: AppStyle.Size.buttonHeight)
            .background(AppStyle.elevated, in: RoundedRectangle(cornerRadius: AppStyle.Radius.card))
            .overlay {
                RoundedRectangle(cornerRadius: AppStyle.Radius.card)
                    .strokeBorder(AppStyle.lineStrong, lineWidth: 1)
            }
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(.rect)
    }
}
