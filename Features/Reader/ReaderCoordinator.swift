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
    private let outline: OutlineCoordinator
    private let highlightsList: HighlightsCoordinator
    private let anchors = TextAnchorService()

    init(
        papers: any PaperRepository,
        bookmarks: any BookmarkRepository,
        files: any PaperFileStoring,
        extractor: any TextExtracting,
        highlights: any HighlightRepository,
        preferences: any ReaderPreferenceStoring = AppSettings(),
        lastPositions: any LastPositionStoring = DefaultsLastPositionStore(),
        colors: any HighlightColorRemembering,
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
        outline = OutlineCoordinator(extractor: self.extractor)
        highlightsList = HighlightsCoordinator(papers: papers, highlights: highlights, open: { _, _ in }, close: {})
    }

    func prepare(_ paper: PaperID, startingAt anchor: TextAnchor) {
        starts[paper] = anchor
    }

    func makeViewModel(for paper: PaperID) -> ReaderViewModel {
        let appearance = ReadingAppearance()
        let highlighting = ReadingHighlights()
        let renderer = PageImageRenderer(anchors: anchors)
        let outline = outline
        return ReaderViewModel(
            paperID: paper,
            papers: papers,
            bookmarks: bookmarks,
            files: files,
            pages: renderer,
            factory: DefaultReadingViewStrategyFactory(extractor: extractor, appearance: appearance, highlights: highlighting, renderer: renderer, anchors: anchors),
            sections: BookmarkSectionFinder(extractor: extractor, anchors: anchors),
            preferences: preferences,
            lastPositions: lastPositions,
            appearance: appearance,
            highlights: highlights,
            highlightSections: HighlightSectionFinder(extractor: extractor, anchoring: anchors),
            colors: colors,
            highlighting: highlighting,
            startAnchor: starts.removeValue(forKey: paper),
            references: ReferenceResolver(extractor: extractor, renderer: renderer),
            hasOutline: { !(await outline.entries(for: $0)).isEmpty },
            copy: { UIPasteboard.general.string = $0 },
            close: close
        )
    }

    func scenes(for model: ReaderViewModel) -> ReaderScenes {
        let outline = outline
        let list = highlightsList
        return ReaderScenes(
            outline: { paper, current, onSelect in
                outline.makeSheet(paper: paper, currentAnchor: current, onSelect: onSelect)
            },
            highlights: { [weak model] paper in
                list.makeHost(for: paper, open: { model?.openHighlight($0) }, close: { model?.showsHighlights = false })
            }
        )
    }

    func makeView(for paper: PaperID) -> ReaderView {
        let model = makeViewModel(for: paper)
        return ReaderView(model: model, scenes: scenes(for: model))
    }
}

@MainActor
struct ReaderScenes {
    var outline: (PaperHandle, TextAnchor?, @escaping (TextAnchor) -> Void) -> OutlineSheet
    var highlights: (PaperID) -> HighlightsHostView
}
