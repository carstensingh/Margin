// Coordinator of the highlights list: builds its view model and view for one paper.
import SwiftUI
import UIKit

@MainActor
final class HighlightsCoordinator {
    private let papers: any PaperRepository
    private let highlights: any HighlightRepository
    private let open: @MainActor (PaperID, HighlightSnapshot) -> Void
    private let close: @MainActor () -> Void

    init(
        papers: any PaperRepository,
        highlights: any HighlightRepository,
        open: @escaping @MainActor (PaperID, HighlightSnapshot) -> Void,
        close: @escaping @MainActor () -> Void
    ) {
        self.papers = papers
        self.highlights = highlights
        self.open = open
        self.close = close
    }

    func makeViewModel(for paper: PaperID) -> HighlightsViewModel {
        HighlightsViewModel(
            paperID: paper,
            papers: papers,
            highlights: highlights,
            open: { [open] highlight in open(paper, highlight) },
            close: close,
            copy: { UIPasteboard.general.string = $0 }
        )
    }

    func makeView(for paper: PaperID) -> HighlightsListView {
        HighlightsListView(model: makeViewModel(for: paper))
    }
}
