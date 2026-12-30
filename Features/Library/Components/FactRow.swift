// Component List Row and its card: 44 point rows with label, value and a trailing slot.
import SwiftUI

struct ListCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .padding(1)
        .background(AppStyle.elevated, in: RoundedRectangle(cornerRadius: AppStyle.Radius.card))
        .clipShape(RoundedRectangle(cornerRadius: AppStyle.Radius.card))
        .overlay {
            RoundedRectangle(cornerRadius: AppStyle.Radius.card)
                .strokeBorder(AppStyle.lineHairline, lineWidth: 1)
        }
    }
}

struct ListRow<Trailing: View>: View {
    let label: String
    var labelColor = AppStyle.inkPrimary
    var isLast = false
    var action: (() -> Void)?
    @ViewBuilder let trailing: Trailing

    var body: some View {
        if let action {
            Button(action: action) { row }
                .buttonStyle(.plain)
        } else {
            row
        }
    }

    private var row: some View {
        HStack(spacing: AppStyle.Spacing.x12) {
            Text(label)
                .font(AppStyle.font(.body))
                .foregroundStyle(labelColor)
                .lineLimit(1)
                .layoutPriority(1)
            trailing
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AppStyle.Spacing.x16)
        .frame(height: AppStyle.Size.listRowHeight)
        .overlay(alignment: .bottom) {
            if !isLast {
                Rectangle()
                    .fill(AppStyle.lineHairline)
                    .frame(height: 1)
            }
        }
        .contentShape(.rect)
    }
}

struct RowValue: View {
    let text: String?
    var color = AppStyle.inkSecondary
    var showsChevron = false

    var body: some View {
        HStack(spacing: 6) {
            if let text {
                Text(text)
                    .font(AppStyle.font(.subheadline))
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            if showsChevron {
                RowChevron()
            }
        }
    }
}

struct RowIcon: View {
    let symbol: String
    let color: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: AppStyle.Size.icon, height: AppStyle.Size.icon)
            .accessibilityHidden(true)
    }
}
