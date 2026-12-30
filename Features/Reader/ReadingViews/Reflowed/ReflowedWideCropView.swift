// Shows a crop wider than the column at page scale, panning sideways inside its container.
import SwiftUI

struct ReflowedWideCropView<Crop: View>: View {
    let vertical: CGFloat
    let horizontal: CGFloat
    let size: CGSize
    @ViewBuilder let crop: () -> Crop

    @State private var offset: CGFloat = 0
    @State private var visible: CGFloat = 1

    private var content: CGFloat {
        size.width + 2 * horizontal
    }

    private var hidden: CGFloat {
        max(content - visible, 0)
    }

    var body: some View {
        ScrollView(.horizontal) {
            crop()
                .frame(width: size.width, height: size.height)
                .padding(.vertical, vertical)
                .padding(.horizontal, horizontal)
        }
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: [CGFloat].self) { geometry in
            [geometry.contentOffset.x, geometry.containerSize.width]
        } action: { _, values in
            offset = values[0]
            visible = max(values[1], 1)
        }
        .padding(.bottom, ReadingStyle.panExtraHeight)
        .overlay(alignment: .leading) { fade(from: .leading).opacity(offset > 1 ? 1 : 0) }
        .overlay(alignment: .trailing) { fade(from: .trailing).opacity(offset < hidden - 1 ? 1 : 0) }
        .overlay(alignment: .bottomLeading) { indicator }
        .frame(maxWidth: .infinity)
        .background(ReadingStyle.paper)
        .clipShape(.rect(cornerRadius: ReadingStyle.cropRadius))
        .overlay(RoundedRectangle(cornerRadius: ReadingStyle.cropRadius).strokeBorder(ReadingStyle.hairline, lineWidth: 1))
    }

    private func fade(from edge: UnitPoint) -> some View {
        LinearGradient(colors: [ReadingStyle.paper, ReadingStyle.paper.opacity(0)], startPoint: edge, endPoint: edge == .leading ? .trailing : .leading)
            .frame(width: ReadingStyle.panFade)
            .allowsHitTesting(false)
    }

    private var indicator: some View {
        let track = max(visible - 2 * ReadingStyle.panIndicator.width, 0)
        let share = min(visible / max(content, 1), 1)
        let travel = track * (1 - share)
        let progress = hidden > 0 ? min(max(offset / hidden, 0), 1) : 0
        return Capsule()
            .fill(ReadingStyle.inkTertiary)
            .frame(width: track * share, height: ReadingStyle.panIndicator.height)
            .padding(.leading, ReadingStyle.panIndicator.width + travel * progress)
            .padding(.bottom, ReadingStyle.panIndicatorBottom)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
