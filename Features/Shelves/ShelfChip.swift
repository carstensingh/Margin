// Component Shelf Chip: a pill toggle with Off and On states, plus the dashed New shelf chip.
import SwiftUI

struct ShelfChipLabel: View {
    let title: String
    let isOn: Bool

    var body: some View {
        HStack(spacing: 6) {
            if isOn {
                Image(systemName: "checkmark")
                    .font(AppStyle.font(.caption).weight(.bold))
                    .foregroundStyle(AppStyle.inkPrimary)
                    .frame(width: AppStyle.Size.smallIcon, height: AppStyle.Size.smallIcon)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(AppStyle.font(.subheadline).weight(isOn ? .semibold : .regular))
                .foregroundStyle(isOn ? AppStyle.accent : AppStyle.inkPrimary)
                .lineLimit(1)
        }
        .padding(.leading, isOn ? AppStyle.Spacing.x12 : AppStyle.Spacing.x14)
        .padding(.trailing, AppStyle.Spacing.x14)
        .frame(height: AppStyle.Size.touchTarget)
        .background(isOn ? AppStyle.accentSoft : AppStyle.elevated, in: RoundedRectangle(cornerRadius: AppStyle.Radius.chip))
        .overlay {
            RoundedRectangle(cornerRadius: AppStyle.Radius.chip)
                .strokeBorder(isOn ? AppStyle.accent : AppStyle.lineStrong, lineWidth: 1)
        }
        .contentShape(.rect)
    }
}

struct ShelfChip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ShelfChipLabel(title: title, isOn: isOn)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct NewShelfChip: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: AppStyle.Spacing.x4) {
                Image(systemName: "plus")
                    .font(AppStyle.font(.footnote).weight(.semibold))
                    .frame(width: AppStyle.Size.smallIcon, height: AppStyle.Size.smallIcon)
                    .accessibilityHidden(true)
                Text("New shelf")
                    .font(AppStyle.font(.subheadline))
                    .lineLimit(1)
            }
            .foregroundStyle(AppStyle.inkPrimary)
            .padding(.leading, AppStyle.Spacing.x10)
            .padding(.trailing, AppStyle.Spacing.x14)
            .frame(height: AppStyle.Size.touchTarget)
            .overlay {
                RoundedRectangle(cornerRadius: AppStyle.Radius.chip)
                    .strokeBorder(AppStyle.lineStrong, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
