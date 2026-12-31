// Component Shelf Row: shelf title, paper count, chevron and a horizontal row of Paper Cards.
import SwiftUI

struct ShelfRowView: View {
    let section: ShelfSection
    let model: LibraryViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: AppStyle.Spacing.x12) {
            Button {
                model.openShelf(section)
            } label: {
                HStack {
                    HStack(alignment: .firstTextBaseline, spacing: AppStyle.Spacing.x8) {
                        Text(section.title)
                            .font(AppStyle.font(.shelfTitle))
                            .foregroundStyle(AppStyle.inkPrimary)
                            .lineLimit(1)
                        Text(PaperFormatting.paperCount(section.papers.count))
                            .font(AppStyle.font(.footnote))
                            .foregroundStyle(AppStyle.inkTertiary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: AppStyle.Spacing.x8)
                    Image(systemName: "chevron.right")
                        .font(AppStyle.font(.subheadline).weight(.semibold))
                        .foregroundStyle(AppStyle.inkPrimary)
                        .opacity(0.55)
                        .frame(width: AppStyle.Size.icon, height: AppStyle.Size.icon)
                        .accessibilityHidden(true)
                }
                .frame(height: 28)
                .padding(.horizontal, AppStyle.Spacing.screenGutter)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if !section.papers.isEmpty {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: AppStyle.Spacing.x12) {
                        ForEach(section.papers) { paper in
                            Button {
                                model.open(paper)
                            } label: {
                                PaperCard(paper: paper)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Paper info") { model.showInfo(paper) }
                                Button("Move to shelf") { model.move(paper) }
                                Button("Remove", role: .destructive) { model.remove(paper) }
                            }
                        }
                    }
                    .padding(.horizontal, AppStyle.Spacing.screenGutter)
                    .frame(height: 186)
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(.bottom, AppStyle.Spacing.x8)
    }
}
