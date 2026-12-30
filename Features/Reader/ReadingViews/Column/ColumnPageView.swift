// Shows the rendered page scaled so one column fills the width, with the previous and step pills.
import SwiftUI
import UIKit

private struct MarkKey: Equatable {
    var marks: [HighlightSnapshot]
    var page: Int
    var steps: Int
}

@MainActor
final class ColumnTravel {
    var offset: CGFloat = 0
    var screen: CGFloat = 0
    var landing: CGFloat = 0
    var touched = false
    var landings = 0
}

struct ColumnSelectionPress: UIGestureRecognizerRepresentable {
    let onBegin: (CGPoint) -> Void
    let onMove: (CGPoint) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.4
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let point = context.converter.localLocation
        switch recognizer.state {
        case .began: onBegin(point)
        case .changed: onMove(point)
        default: break
        }
    }
}

struct ColumnPageView: View {
    let model: ColumnReadingModel

    @State private var scroll = ScrollPosition(edge: .top)
    @State private var overscroll: CGFloat = 0
    @State private var travel = ColumnTravel()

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
                stepPill(label, back: false) { model.stepForward() }
                    .padding(.trailing, ReadingStyle.pillTrailing)
                    .padding(.bottom, ReadingStyle.pillBottom)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let label = model.previousLabel {
                stepPill(label, back: true) { model.stepBackward() }
                    .padding(.leading, ReadingStyle.pillTrailing)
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
            .accessibilityValue(model.marksSummary)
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
        .onScrollGeometryChange(for: CGSize.self) { geometry in
            CGSize(width: (geometry.contentOffset.y + geometry.contentInsets.top).rounded(), height: geometry.containerSize.height)
        } action: { _, seen in
            travel.offset = seen.width
            travel.screen = seen.height
        }
        .onScrollPhaseChange { old, new in
            if new == .interacting || new == .tracking {
                if travel.landings != model.highlights.landings {
                    travel.landings = model.highlights.landings
                    travel.landing = travel.offset
                }
                travel.touched = true
            }
            if new == .idle, travel.touched {
                travel.touched = false
                let top = model.pageSize.height - (travel.offset + ReadingStyle.textGutter) / scale
                model.scrolled(toTop: top, moved: travel.offset - travel.landing, screen: travel.screen)
            }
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
            travel.landing = max(top - ReadingStyle.textGutter, 0)
            travel.touched = false
            scroll.scrollTo(y: travel.landing)
        }
    }

    private func place(_ rect: CGRect, scale: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX * scale - ReadingStyle.markOutset,
            y: (model.pageSize.height - rect.maxY) * scale,
            width: rect.width * scale + ReadingStyle.markOutset * 2,
            height: rect.height * scale
        )
    }

    private func marks(scale: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(model.marks) { mark in
                ForEach(Array(mark.rects.enumerated()), id: \.offset) { _, rect in
                    let placed = place(rect, scale: scale)
                    AppStyle.highlight(mark.color)
                        .frame(width: placed.width, height: placed.height)
                        .offset(x: placed.minX, y: placed.minY)
                        .onTapGesture { model.highlights.onTap(mark.id) }
                }
            }
            ForEach(Array(model.selectedRects.enumerated()), id: \.offset) { _, rect in
                let placed = place(rect, scale: scale)
                ReadingStyle.accent.opacity(ReadingStyle.pageSelectionOpacity)
                    .frame(width: placed.width, height: placed.height)
                    .offset(x: placed.minX, y: placed.minY)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: model.pageSize.width * scale, height: model.pageSize.height * scale, alignment: .topLeading)
        .blendMode(.multiply)
        .overlay(alignment: .topLeading) { handles(scale: scale) }
        .coordinateSpace(.named("column-page"))
        .environment(\.colorScheme, .light)
    }

    @ViewBuilder private func handles(scale: CGFloat) -> some View {
        if let first = model.selectedRects.first, let last = model.selectedRects.last {
            let start = place(first, scale: scale)
            let end = place(last, scale: scale)
            let dot = ReadingStyle.handleDot
            let stem = ReadingStyle.handleStem
            ZStack(alignment: .topLeading) {
                ReadingStyle.accent
                    .frame(width: stem.width, height: start.height + stem.height)
                    .offset(x: start.minX - stem.width / 2, y: start.minY - stem.height)
                handle(scale: scale) { await model.moveSelectionStart(to: $0) }
                    .position(x: start.minX, y: start.minY - stem.height - dot / 2)
                ReadingStyle.accent
                    .frame(width: stem.width, height: end.height + stem.height)
                    .offset(x: end.maxX - stem.width / 2, y: end.minY)
                handle(scale: scale) { await model.moveSelectionEnd(to: $0) }
                    .position(x: end.maxX, y: end.maxY + stem.height + dot / 2)
            }
            .frame(width: model.pageSize.width * scale, height: model.pageSize.height * scale, alignment: .topLeading)
        }
    }

    private func handle(scale: CGFloat, move: @escaping (CGPoint) async -> Void) -> some View {
        Circle()
            .fill(ReadingStyle.accent)
            .frame(width: ReadingStyle.handleDot, height: ReadingStyle.handleDot)
            .frame(width: ReadingStyle.pillHeight, height: ReadingStyle.pillHeight)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named("column-page"))
                    .onChanged { value in
                        let point = pagePoint(value.location, scale: scale)
                        Task { await move(point) }
                    }
                    .onEnded { _ in model.handleReleased() }
            )
    }

    private func selecting(scale: CGFloat) -> ColumnSelectionPress {
        ColumnSelectionPress { point in
            let place = pagePoint(point, scale: scale)
            Task { await model.beginSelection(at: place) }
        } onMove: { point in
            let place = pagePoint(point, scale: scale)
            Task { await model.extendSelection(to: place) }
        }
    }

    private func pagePoint(_ point: CGPoint, scale: CGFloat) -> CGPoint {
        CGPoint(x: point.x / scale, y: model.pageSize.height - point.y / scale)
    }

    private func stepPill(_ label: String, back: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 2) {
                if back {
                    chevron("chevron.left")
                }
                Text(label)
                    .font(.caption)
                    .foregroundStyle(ReadingStyle.inkSecondary)
                if !back {
                    chevron("chevron.right")
                }
            }
            .padding(.leading, back ? 9 : 17)
            .padding(.trailing, back ? 17 : 9)
            .frame(height: ReadingStyle.pillHeight)
            .background(ReadingStyle.glass, in: .capsule)
            .overlay(Capsule().strokeBorder(ReadingStyle.hairline, lineWidth: 1))
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }

    private func chevron(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(ReadingStyle.inkPrimary.opacity(0.6))
            .frame(width: ReadingStyle.iconSize, height: ReadingStyle.iconSize)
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
