// Reading strategy that shows the original page and steps through it one column at a time.
import Foundation

@MainActor
final class ColumnReadingStrategy: ReadingViewStrategy {
    let mode = ReadingMode.column
    private let extractor: any TextExtracting
    private let renderer: PageImageRenderer
    private let anchors: TextAnchorService
    private let highlights: ReadingHighlights
    private var model: ColumnReadingModel?

    init(extractor: any TextExtracting, renderer: PageImageRenderer, anchors: TextAnchorService, highlights: ReadingHighlights) {
        self.extractor = extractor
        self.renderer = renderer
        self.anchors = anchors
        self.highlights = highlights
    }

    func makeView(paper: PaperHandle, position: ReadingPosition, events: ReadingEvents) -> AnyReadingView {
        let model = ColumnReadingModel(paper: paper, extractor: extractor, renderer: renderer, events: events, highlights: highlights, anchors: anchors)
        self.model = model
        model.show(position)
        return AnyReadingView(ColumnPageView(model: model))
    }

    func scroll(to position: ReadingPosition) {
        model?.show(position)
    }
}
