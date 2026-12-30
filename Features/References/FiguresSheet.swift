// Frame 14 Figures list: figures and tables in paper order with thumbnails, each row opening its popup.
import SwiftUI

struct FiguresSheet: View {
    let entries: [FigureEntry]
    let thumbnail: (FigureEntry) async -> CGImage?
    let onSelect: (FigureEntry) -> Void
    @Environment(\.dismiss) private var dismiss

    static let rowHeight: CGFloat = 60

    static func height(rows: Int) -> CGFloat {
        min(448, 96 + CGFloat(rows) * rowHeight)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(entries) { entry in
                        row(entry)
                    }
                }
                .padding(.top, AppStyle.Spacing.x8)
                .padding(.horizontal, 21)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .marginSheet(height: Self.height(rows: entries.count))
    }

    private var header: some View {
        HStack {
            Text("Figures")
                .font(AppStyle.font(.title3))
                .foregroundStyle(AppStyle.inkPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                dismiss()
            } label: {
                Text("Done")
                    .font(AppStyle.font(.headline))
                    .foregroundStyle(AppStyle.accent)
                    .frame(height: AppStyle.Size.touchTarget)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .frame(height: 52)
        .padding(.top, 21)
        .padding(.bottom, 4)
        .padding(.horizontal, 21)
    }

    private func row(_ entry: FigureEntry) -> some View {
        Button {
            dismiss()
            onSelect(entry)
        } label: {
            HStack(spacing: AppStyle.Spacing.x12) {
                FigureThumbnail(entry: entry, load: thumbnail)
                Text(entry.label)
                    .font(AppStyle.font(.body))
                    .foregroundStyle(AppStyle.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text("\(entry.popup.pageIndex + 1)")
                    .font(AppStyle.font(.subheadline))
                    .foregroundStyle(AppStyle.inkSecondary)
            }
            .frame(height: Self.rowHeight)
            .overlay(alignment: .bottom) {
                if entry.id != entries.last?.id {
                    Rectangle()
                        .fill(AppStyle.lineHairline)
                        .frame(height: 1)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(entry.label), page \(entry.popup.pageIndex + 1)")
    }
}

private struct FigureThumbnail: View {
    let entry: FigureEntry
    let load: (FigureEntry) async -> CGImage?
    @State private var image: CGImage?

    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(AppStyle.paper)
            .overlay {
                if let image {
                    Image(decorative: image, scale: 3)
                        .resizable()
                        .scaledToFit()
                        .padding(4)
                }
            }
            .clipShape(.rect(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(AppStyle.lineHairline, lineWidth: 1)
            }
            .frame(width: 56, height: 40)
            .accessibilityHidden(true)
            .task(id: entry.popup.id) {
                image = await load(entry)
            }
    }
}
