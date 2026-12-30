// Component Paper Card: cover, two line Charter title and one line of authors and year.
import SwiftUI

struct PaperCard: View {
    let paper: PaperSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: AppStyle.Spacing.x8) {
            PaperCover(hasBookmark: paper.hasBookmark)
            Text(paper.title)
                .font(AppStyle.font(.cardTitle))
                .lineSpacing(AppStyle.lineSpacing(.cardTitle))
                .foregroundStyle(AppStyle.inkPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(PaperFormatting.cardLine(paper))
                .font(AppStyle.font(.footnote))
                .foregroundStyle(AppStyle.inkSecondary)
                .lineLimit(1)
        }
        .frame(width: AppStyle.Size.paperCardCover, height: 186, alignment: .topLeading)
        .contentShape(.rect)
    }
}
