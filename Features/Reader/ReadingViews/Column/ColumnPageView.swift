// Shows the rendered page scaled so one column fills the width, with the Next column pill.
import SwiftUI

private struct MarkKey: Equatable {
    var marks: [HighlightSnapshot]
    var page: Int
    var steps: Int
}

struct ColumnPageView: View {
    let model: ColumnReadingModel

    @State private var scroll = ScrollPosition(edge: .top)
    @State private var overscroll: CGFloat = 0

    private let stepThreshold: CGFloat = 56

    var body: some View {
        GeometryReader { proxy in
            if model.pageFailed {
                PagePlaceholderView(pageNumber: model.pageIndex + 1)
            } else {
                page(in: proxy.size)
            }
        }
        .padding(.top, ReadingStyle.columnTopInset)
        .padding(.bottom, ReadingStyle.columnBottomInset)
        .background(ReadingStyle.sunken.ignoresSafeArea())
        .overlay(alignment: .top) {
            VStack(spacing: 0) {
                ReadingStyle.sunken
                    .ignoresSafeArea(.container, edges: .top)
                    .frame(height: 0)
                fade(from: .top, height: ReadingStyle.columnTopInset)
            }
        }
        .overlay {
            ZStack(alignment: .bottom) {
                Color.clear
                fade(from: .bottom, height: ReadingStyle.reflowedBottomFade)
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .allowsHitTesting(false)
        }
        .overlay(alignment: .bottomTrailing) {
            if let label = model.stepLabel {
                stepPill(label)
                    .padding(.trailing, ReadingStyle.pillTrailing)
                    .padding(.bottom, ReadingStyle.pillBottom)
            }
        }
    }

    private func scale(for width: CGFloat) -> CGFloat {
        guard let region = model.region, region.bounds.width > 0 else { return 1 }
        return max(width - ReadingStyle.textGutter - ReadingStyle.columnTrailingInset, 1) / region.bounds.width
    }

    private func page(in size: CGSize) -> some View {
        let scale = scale(for: size.width)
        let region = model.region?.bounds ?? .zero
        let height = model.pageSize.height * scale
        return ScrollView(.vertical) {
            Group {
                if let image = model.pageImage {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .interpolation(.high)
                } else {
                    ReadingStyle.paper
                }
            }
            .frame(width: model.pageSize.width * scale, height: height)
            .overlay(alignment: .topLeading) { marks(scale: scale) }
            .contentShape(.rect)
            .onTapGesture { model.clearSelection() }
            .gesture(selecting(scale: scale))
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { frame in
                model.layoutChanged(imageFrame: frame, scale: scale)
            }
            .offset(x: ReadingStyle.textGutter - region.minX * scale)
            .frame(width: size.width, height: height, alignment: .topLeading)
            .clipped()
            .accessibilityElement()
            .accessibilityLabel(model.regionText)
        }
        .scrollPosition($scroll)
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.always)
        .background(ReadingStyle.paper)
        .clipped()
        .shadow(color: ReadingStyle.shadow, radius: 5, x: 0, y: 2)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            let offset = geometry.contentOffset.y + geometry.contentInsets.top
            let limit = max(geometry.contentSize.height - geometry.containerSize.height, 0)
            return offset < 0 ? offset : max(offset - limit, 0)
        } action: { _, distance in
            overscroll = distance
        }
        .onScrollPhaseChange { old, new in
            guard old == .interacting, new != .interacting else { return }
            if overscroll > stepThreshold {
                model.stepForward()
            } else if overscroll < -stepThreshold {
                model.stepBackward()
            }
        }
        .task(id: MarkKey(marks: model.highlights.marks, page: model.pageIndex, steps: model.stepCount)) {
            await model.refreshMarks()
        }
        .onChange(of: model.highlights.selection?.source) {
            model.selectionDropped()
        }
        .onChange(of: model.stepCount, initial: true) {
            let top = (model.pageSize.height - (model.focus ?? region).maxY) * scale
            scroll.scrollTo(y: max(top - ReadingStyle.textGutter, 0))
        }
    }

    private func place(_ rect: CGRect, scale: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX * scale,
            y: (model.pageSize.height - rect.maxY) * scale,
            width: rect.width * scale,
            height: rect.height * scale
        )
    }

    private func marks(scale: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(model.marks) { mark in
                ForEach(Array(mark.rects.enumerated()), id: \.offset) { _, rect in
                    let placed = place(rect, scale: scale)
                    RoundedRectangle(cornerRadius: ReadingStyle.markRadius)
                        .fill(AppStyle.highlight(mark.color))
                        .frame(width: placed.width, height: placed.height)
                        .offset(x: placed.minX, y: placed.minY)
                        .onTapGesture { model.highlights.onTap(mark.id) }
                }
            }
            ForEach(Array(model.selectedRects.enumerated()), id: \.offset) { _, rect in
                let placed = place(rect, scale: scale)
                RoundedRectangle(cornerRadius: ReadingStyle.markRadius)
                    .fill(ReadingStyle.accentSoft)
                    .frame(width: placed.width, height: placed.height)
                    .offset(x: placed.minX, y: placed.minY)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: model.pageSize.width * scale, height: model.pageSize.height * scale, alignment: .topLeading)
        .blendMode(.multiply)
        .environment(\.colorScheme, .light)
    }

    private func selecting(scale: CGFloat) -> some Gesture {
        LongPressGesture(minimumDuration: 0.4)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .onChanged { value in
                guard case .second(true, let drag) = value, let drag else { return }
                let moved = abs(drag.translation.width) + abs(drag.translation.height) > 4
                let point = pagePoint(moved ? drag.location : drag.startLocation, scale: scale)
                Task {
                    if moved {
                        await model.extendSelection(to: point)
                    } else {
                        await model.beginSelection(at: point)
                    }
                }
            }
    }

    private func pagePoint(_ point: CGPoint, scale: CGFloat) -> CGPoint {
        CGPoint(x: point.x / scale, y: model.pageSize.height - point.y / scale)
    }

    private func stepPill(_ label: String) -> some View {
        Button {
            model.stepForward()
        } label: {
            HStack(spacing: 2) {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(ReadingStyle.inkSecondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(ReadingStyle.inkPrimary.opacity(0.6))
                    .frame(width: ReadingStyle.iconSize, height: ReadingStyle.iconSize)
            }
            .padding(.leading, 17)
            .padding(.trailing, 9)
            .frame(height: ReadingStyle.pillHeight)
            .background(ReadingStyle.glass, in: .capsule)
            .overlay(Capsule().strokeBorder(ReadingStyle.hairline, lineWidth: 1))
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }

    private func fade(from edge: UnitPoint, height: CGFloat) -> some View {
        LinearGradient(
            colors: [ReadingStyle.sunken, ReadingStyle.sunken.opacity(0)],
            startPoint: edge,
            endPoint: edge == .top ? .bottom : .top
        )
        .frame(height: height)
        .allowsHitTesting(false)
    }
}
