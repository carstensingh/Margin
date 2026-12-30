// Coordinator of the reader flow: builds the reader view model and view for a paper.
import SwiftUI
import UIKit

@MainActor
final class ReaderCoordinator {
    private let papers: any PaperRepository
    private let bookmarks: any BookmarkRepository
    private let files: any PaperFileStoring
    private let extractor: any TextExtracting
    private let highlights: any HighlightRepository
    private var starts: [PaperID: TextAnchor] = [:]
    private let preferences: any ReaderPreferenceStoring
    private let lastPositions: any LastPositionStoring
    private let colors: any HighlightColorRemembering
    private let close: @MainActor () -> Void

    init(
        papers: any PaperRepository,
        bookmarks: any BookmarkRepository,
        files: any PaperFileStoring,
        extractor: any TextExtracting,
        highlights: any HighlightRepository,
        preferences: any ReaderPreferenceStoring = AppSettings(),
        lastPositions: any LastPositionStoring = DefaultsLastPositionStore(),
        colors: any HighlightColorRemembering = DefaultsHighlightColorMemory(),
        close: @escaping @MainActor () -> Void
    ) {
        self.papers = papers
        self.bookmarks = bookmarks
        self.files = files
        self.extractor = ScanPreferenceExtractor(wrapped: extractor, preferences: preferences)
        self.highlights = highlights
        self.preferences = preferences
        self.lastPositions = lastPositions
        self.colors = colors
        self.close = close
    }

    func prepare(_ paper: PaperID, startingAt anchor: TextAnchor) {
        starts[paper] = anchor
    }

    func makeViewModel(for paper: PaperID) -> ReaderViewModel {
        let appearance = ReadingAppearance()
        let highlighting = ReadingHighlights()
        return ReaderViewModel(
            paperID: paper,
            papers: papers,
            bookmarks: bookmarks,
            files: files,
            pages: PageImageRenderer(),
            factory: DefaultReadingViewStrategyFactory(extractor: extractor, appearance: appearance, highlights: highlighting),
            sections: BookmarkSectionFinder(extractor: extractor),
            preferences: preferences,
            lastPositions: lastPositions,
            appearance: appearance,
            highlights: highlights,
            highlightSections: HighlightSectionFinder(extractor: extractor, anchoring: TextAnchorService()),
            colors: colors,
            highlighting: highlighting,
            startAnchor: starts.removeValue(forKey: paper),
            references: ReferenceResolver(extractor: extractor),
            outline: OutlineCoordinator(extractor: extractor),
            copy: { UIPasteboard.general.string = $0 },
            close: close
        )
    }

    func makeView(for paper: PaperID) -> ReaderView {
        ReaderView(model: makeViewModel(for: paper))
    }
}
