// The Continue reading card on the Library: thumbnail, label, paper title and chevron.
import SwiftUI

struct ContinueReadingCard: View {
    let paper: PaperSnapshot

    var body: some View {
        HStack(spacing: AppStyle.Spacing.x12) {
            PaperThumbnail(kind: .continueReading, hasBookmark: paper.hasBookmark)
            VStack(alignment: .leading, spacing: 2) {
                Text("Continue reading")
                    .font(AppStyle.font(.caption))
                    .foregroundStyle(AppStyle.inkTertiary)
                Text(paper.title)
                    .font(AppStyle.font(.cardTitle))
                    .lineSpacing(AppStyle.lineSpacing(.cardTitle))
                    .foregroundStyle(AppStyle.inkPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            RowChevron()
        }
        .padding(AppStyle.Spacing.x12)
        .frame(minHeight: 84)
        .background {
            RoundedRectangle(cornerRadius: AppStyle.Radius.card)
                .fill(AppStyle.elevated)
                .shadow(color: AppStyle.shadow, radius: 3, x: 0, y: 1)
        }
        .overlay {
            RoundedRectangle(cornerRadius: AppStyle.Radius.card)
                .strokeBorder(AppStyle.lineHairline, lineWidth: 1)
        }
        .contentShape(.rect)
    }
}
