// Frame 04c: destructive confirmation over a scrim, a titled action card and a separate Cancel card.
import SwiftUI

struct ConfirmationCard: View {
    let title: String
    let actionTitle: String
    let confirm: () -> Void
    let cancel: () -> Void
    @State private var isShown = false

    var body: some View {
        ZStack(alignment: .bottom) {
            AppStyle.scrim
                .ignoresSafeArea()
                .opacity(isShown ? 1 : 0)
                .onTapGesture(perform: cancel)
                .accessibilityHidden(true)
            VStack(spacing: AppStyle.Spacing.x8) {
                VStack(spacing: 0) {
                    Text(title)
                        .font(AppStyle.font(.footnote))
                        .foregroundStyle(AppStyle.inkSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .frame(height: AppStyle.Size.buttonHeight)
                        .accessibilityAddTraits(.isHeader)
                    Button(action: confirm) {
                        Text(actionTitle)
                            .font(AppStyle.font(.body))
                            .foregroundStyle(AppStyle.error)
                            .frame(maxWidth: .infinity)
                            .frame(height: 56)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
                .background(AppStyle.elevated, in: .rect(cornerRadius: AppStyle.Radius.confirmationCard))
                Button(action: cancel) {
                    Text("Cancel")
                        .font(AppStyle.font(.headline))
                        .foregroundStyle(AppStyle.accent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(AppStyle.elevated, in: .rect(cornerRadius: AppStyle.Radius.confirmationCard))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, AppStyle.Spacing.x16)
            .offset(y: isShown ? 0 : 240)
        }
        .presentationBackground(.clear)
        .onAppear {
            withAnimation(.easeOut(duration: 0.25)) {
                isShown = true
            }
        }
    }
}
