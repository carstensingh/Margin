// Reading strategy that shows the original page and steps through it one column at a time.
import Foundation

@MainActor
final class ColumnReadingStrategy: ReadingViewStrategy {
    let mode = ReadingMode.column
    private let extractor: any TextExtracting
    private let renderer = PageImageRenderer()
    private let highlights: ReadingHighlights
    private var model: ColumnReadingModel?

    init(extractor: any TextExtracting, highlights: ReadingHighlights = ReadingHighlights()) {
        self.extractor = extractor
        self.highlights = highlights
    }

    func makeView(paper: PaperHandle, position: ReadingPosition, events: ReadingEvents) -> AnyReadingView {
        let model = ColumnReadingModel(paper: paper, extractor: extractor, renderer: renderer, events: events, highlights: highlights)
        self.model = model
        model.show(position)
        return AnyReadingView(ColumnPageView(model: model))
    }

    func position(from visibleRegion: VisibleRegion) -> ReadingPosition {
        model?.position(from: visibleRegion) ?? ReadingPosition(pageIndex: visibleRegion.pageIndex, anchor: nil, mode: mode)
    }

    func scroll(to position: ReadingPosition) {
        model?.show(position)
    }

    func highlightRects(for anchor: TextAnchor) -> [PageRect] {
        model?.highlightRects(for: anchor) ?? []
    }
}
