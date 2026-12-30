// Component Highlight Chip: a 36 point color circle with the color's shape glyph and optional ring.
import SwiftUI

struct HighlightChip: View {
    let color: HighlightColor
    var isSelected = false

    var body: some View {
        Circle()
            .fill(AppStyle.highlight(color))
            .frame(width: AppStyle.Size.highlightChip, height: AppStyle.Size.highlightChip)
            .overlay { glyph.foregroundStyle(AppStyle.inkPrimary.opacity(0.6)) }
            .overlay {
                if isSelected {
                    Circle()
                        .strokeBorder(AppStyle.inkPrimary, lineWidth: 2)
                        .frame(width: AppStyle.Size.touchTarget, height: AppStyle.Size.touchTarget)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(color.title)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder private var glyph: some View {
        switch color.shape {
        case .circle:
            Circle().frame(width: 12, height: 12)
        case .square:
            RoundedRectangle(cornerRadius: 1.5).frame(width: 11, height: 11)
        case .triangle:
            HighlightTriangle().frame(width: 13, height: 11.5)
        case .diamond:
            HighlightDiamond().frame(width: 13, height: 13)
        }
    }
}

struct HighlightChipTarget: View {
    let color: HighlightColor
    var isSelected = false

    var body: some View {
        HighlightChip(color: color, isSelected: isSelected)
            .frame(width: AppStyle.Size.touchTarget, height: AppStyle.Size.touchTarget)
            .contentShape(.rect)
            .accessibilityElement()
            .accessibilityLabel(color.title)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .padding(.horizontal, (AppStyle.Size.highlightChip - AppStyle.Size.touchTarget) / 2)
    }
}

struct HighlightTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

struct HighlightDiamond: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

extension HighlightColor {
    var title: String {
        switch self {
        case .yellow: "Yellow, circle"
        case .rose: "Rose, square"
        case .sage: "Sage, triangle"
        case .sky: "Sky, diamond"
        }
    }
}
