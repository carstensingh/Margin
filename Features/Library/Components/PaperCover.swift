// Drawn abstract paper pages: the card cover and the small thumbnail, with optional bookmark tab.
import SwiftUI

private struct Bar: View {
    let width: CGFloat
    let height: CGFloat
    let x: CGFloat
    let y: CGFloat
    let color: Color
    var radius: CGFloat = 0

    var body: some View {
        RoundedRectangle(cornerRadius: radius)
            .fill(color)
            .frame(width: width, height: height)
            .offset(x: x, y: y)
    }
}

struct PaperCover: View {
    let hasBookmark: Bool

    private let lineRows: [CGFloat] = [40, 46, 52, 58, 64, 70, 76]

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: AppStyle.Radius.cover)
                .fill(AppStyle.elevated)
                .shadow(color: AppStyle.shadow, radius: 3, x: 0, y: 1)
            RoundedRectangle(cornerRadius: AppStyle.Radius.cover)
                .strokeBorder(AppStyle.lineHairline, lineWidth: 1)
            Bar(width: 96, height: 5, x: 18, y: 16, color: AppStyle.inkPrimary.opacity(0.75), radius: 1)
            Bar(width: 60, height: 3, x: 18, y: 26, color: AppStyle.inkTertiary, radius: 1)
            ForEach(Array(lineRows.enumerated()), id: \.offset) { index, y in
                Bar(width: index == 4 ? 40 : 54, height: 2, x: 18, y: y, color: AppStyle.lineStrong)
                Bar(width: index == 6 ? 40 : 54, height: 2, x: 78, y: y, color: AppStyle.lineStrong)
            }
            if hasBookmark {
                Bar(width: 12, height: 16, x: 128, y: -1, color: AppStyle.accent)
            }
        }
        .frame(width: AppStyle.Size.paperCardCover, height: 108)
        .accessibilityHidden(true)
    }
}

struct PaperThumbnail: View {
    enum Kind {
        case continueReading
        case listRow
    }

    let kind: Kind
    var hasBookmark = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4)
                .fill(kind == .continueReading ? AppStyle.sunken : AppStyle.elevated)
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(AppStyle.lineHairline, lineWidth: 1)
            switch kind {
            case .continueReading:
                Bar(width: 22, height: 3, x: 7, y: 9, color: AppStyle.inkPrimary.opacity(0.7))
                Bar(width: 28, height: 1.5, x: 7, y: 18, color: AppStyle.lineStrong)
                Bar(width: 28, height: 1.5, x: 7, y: 23, color: AppStyle.lineStrong)
                Bar(width: 20, height: 1.5, x: 7, y: 28, color: AppStyle.lineStrong)
                if hasBookmark {
                    Bar(width: 8, height: 11, x: 30, y: -1, color: AppStyle.accent)
                }
            case .listRow:
                Bar(width: 26, height: 3, x: 8, y: 10, color: AppStyle.inkPrimary.opacity(0.7))
                Bar(width: 32, height: 1.5, x: 8, y: 20, color: AppStyle.lineStrong)
                Bar(width: 32, height: 1.5, x: 8, y: 25, color: AppStyle.lineStrong)
                Bar(width: 32, height: 1.5, x: 8, y: 30, color: AppStyle.lineStrong)
                Bar(width: 24, height: 1.5, x: 8, y: 35, color: AppStyle.lineStrong)
            }
        }
        .frame(width: kind == .continueReading ? 42 : 48, height: kind == .continueReading ? 58 : 64)
        .accessibilityHidden(true)
    }
}
