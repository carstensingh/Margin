// Factory Method that creates the reading strategy for a reading mode.
import Foundation

struct DefaultReadingViewStrategyFactory: ReadingViewStrategyFactory {
    let extractor: any TextExtracting
    let appearance: ReadingAppearance?
    let highlights: ReadingHighlights?

    init(extractor: any TextExtracting, appearance: ReadingAppearance? = nil, highlights: ReadingHighlights? = nil) {
        self.extractor = extractor
        self.highlights = highlights
        self.appearance = appearance
    }

    @MainActor func make(_ mode: ReadingMode) -> any ReadingViewStrategy {
        switch mode {
        case .reflowed:
            ReflowedReadingStrategy(extractor: extractor, appearance: appearance ?? ReadingAppearance(), highlights: highlights ?? ReadingHighlights())
        case .column:
            ColumnReadingStrategy(extractor: extractor, highlights: highlights ?? ReadingHighlights())
        }
    }
}
