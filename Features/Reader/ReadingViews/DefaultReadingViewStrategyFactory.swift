// Factory Method that creates the reading strategy for a reading mode.
import Foundation

struct DefaultReadingViewStrategyFactory: ReadingViewStrategyFactory {
    let extractor: any TextExtracting
    let appearance: ReadingAppearance?
    let highlights: ReadingHighlights?
    let renderer: PageImageRenderer
    let anchors: TextAnchorService

    init(
        extractor: any TextExtracting,
        appearance: ReadingAppearance? = nil,
        highlights: ReadingHighlights? = nil,
        renderer: PageImageRenderer? = nil,
        anchors: TextAnchorService = TextAnchorService()
    ) {
        self.extractor = extractor
        self.highlights = highlights
        self.appearance = appearance
        self.renderer = renderer ?? PageImageRenderer(anchors: anchors)
        self.anchors = anchors
    }

    @MainActor func make(_ mode: ReadingMode) -> any ReadingViewStrategy {
        switch mode {
        case .reflowed:
            ReflowedReadingStrategy(extractor: extractor, renderer: renderer, anchors: anchors, appearance: appearance ?? ReadingAppearance(), highlights: highlights ?? ReadingHighlights())
        case .column:
            ColumnReadingStrategy(extractor: extractor, renderer: renderer, anchors: anchors, highlights: highlights ?? ReadingHighlights())
        }
    }
}
