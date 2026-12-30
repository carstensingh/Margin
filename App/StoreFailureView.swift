// Frame 00: full-screen state shown when the library store cannot be opened, with Try again.
import SwiftUI

struct StoreFailureView: View {
    let retry: () -> Void

    var body: some View {
        ZStack {
            AppStyle.page.ignoresSafeArea()
            VStack(spacing: AppStyle.Spacing.x12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: AppStyle.Size.icon, weight: .regular))
                    .foregroundStyle(AppStyle.inkPrimary)
                    .frame(width: AppStyle.Size.icon, height: AppStyle.Size.icon)
                    .accessibilityHidden(true)
                Text("Library can't be opened")
                    .font(AppStyle.font(.shelfTitle))
                    .foregroundStyle(AppStyle.inkPrimary)
                    .multilineTextAlignment(.center)
                Button(action: retry) {
                    Text("Try again")
                        .font(AppStyle.font(.headline))
                        .foregroundStyle(AppStyle.inkOnAccent)
                        .frame(width: AppStyle.Size.primaryButton.width, height: AppStyle.Size.primaryButton.height)
                        .background(AppStyle.accent, in: RoundedRectangle(cornerRadius: AppStyle.Radius.card))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
