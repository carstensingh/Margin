// Component Paper List Row: thumbnail, two line title, one metadata line and chevron.
import SwiftUI

struct PaperListRow: View {
    let paper: PaperSnapshot

    var body: some View {
        HStack(spacing: AppStyle.Spacing.x12) {
            PaperThumbnail(kind: .listRow)
            VStack(alignment: .leading, spacing: 3) {
                Text(paper.title)
                    .font(AppStyle.font(.cardTitle))
                    .lineSpacing(AppStyle.lineSpacing(.cardTitle))
                    .foregroundStyle(AppStyle.inkPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(PaperFormatting.listLine(paper))
                    .font(AppStyle.font(.footnote))
                    .foregroundStyle(AppStyle.inkSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            RowChevron()
        }
        .padding(.vertical, AppStyle.Spacing.x12)
        .frame(minHeight: AppStyle.Size.paperListRow)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(AppStyle.lineHairline)
                .frame(height: 1)
        }
        .contentShape(.rect)
    }
}
