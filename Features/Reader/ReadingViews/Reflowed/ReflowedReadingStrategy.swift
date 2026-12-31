// Reading strategy that shows extracted text as one continuously scrolling column.
import Foundation

@MainActor
final class ReflowedReadingStrategy: ReadingViewStrategy {
    let mode = ReadingMode.reflowed
    private let extractor: any TextExtracting
    private let renderer: PageImageRenderer
    private let anchors: TextAnchorService
    private let appearance: ReadingAppearance
    private let highlights: ReadingHighlights
    private var model: ReflowedReadingModel?

    init(extractor: any TextExtracting, renderer: PageImageRenderer, anchors: TextAnchorService, appearance: ReadingAppearance, highlights: ReadingHighlights) {
        self.extractor = extractor
        self.renderer = renderer
        self.anchors = anchors
        self.highlights = highlights
        self.appearance = appearance
    }

    func makeView(paper: PaperHandle, position: ReadingPosition, events: ReadingEvents) -> AnyReadingView {
        let model = ReflowedReadingModel(paper: paper, extractor: extractor, renderer: renderer, events: events, appearance: appearance, highlights: highlights, anchors: anchors)
        self.model = model
        if position.pageIndex > 0 || position.anchor != nil {
            model.scroll(to: position)
        }
        return AnyReadingView(ReflowedPageView(model: model))
    }

    func scroll(to position: ReadingPosition) {
        model?.scroll(to: position)
    }
}
