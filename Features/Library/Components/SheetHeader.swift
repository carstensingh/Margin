// Sheet header with grabber, centered title and leading and trailing text actions.
import SwiftUI

struct SheetHeader: View {
    let title: String
    let confirmTitle: String
    var canConfirm = true
    let cancel: () -> Void
    let confirm: () -> Void

    var body: some View {
        ZStack {
            Text(title)
                .font(AppStyle.font(.headline))
                .foregroundStyle(AppStyle.inkPrimary)
                .lineLimit(1)
            HStack {
                Button(action: cancel) {
                    Text("Cancel")
                        .font(AppStyle.font(.body))
                        .foregroundStyle(AppStyle.accent)
                        .frame(height: AppStyle.Size.touchTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                Spacer()
                Button(action: confirm) {
                    Text(confirmTitle)
                        .font(AppStyle.font(.headline))
                        .foregroundStyle(AppStyle.accent)
                        .frame(height: AppStyle.Size.touchTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(!canConfirm)
                .opacity(canConfirm ? 1 : 0.4)
            }
        }
        .padding(.top, AppStyle.Spacing.x24)
        .padding(.bottom, AppStyle.Spacing.x8)
        .padding(.horizontal, AppStyle.Spacing.contentGutter)
    }
}

extension View {
    func marginSheet(height: CGFloat? = nil) -> some View {
        presentationDetents(height.map { [.height($0)] } ?? [.large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(AppStyle.Radius.sheetTop)
            .presentationBackground(AppStyle.elevated)
            .tint(AppStyle.accent)
    }
}
