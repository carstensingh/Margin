// The four repositories as one injectable value, built from a model container or a store outcome.
import Foundation
import SwiftData

struct RepositorySet: Sendable {
    let papers: any PaperRepository
    let shelves: any ShelfRepository
    let highlights: any HighlightRepository
    let bookmarks: any BookmarkRepository

    init(
        papers: any PaperRepository,
        shelves: any ShelfRepository,
        highlights: any HighlightRepository,
        bookmarks: any BookmarkRepository
    ) {
        self.papers = papers
        self.shelves = shelves
        self.highlights = highlights
        self.bookmarks = bookmarks
    }

    init(container: ModelContainer) {
        let paperChanges = RepositoryChangeBroadcaster()
        let shelfChanges = RepositoryChangeBroadcaster()
        self.init(
            papers: SwiftDataPaperRepository(container: container, paperChanges: paperChanges, shelfChanges: shelfChanges),
            shelves: SwiftDataShelfRepository(container: container, paperChanges: paperChanges, shelfChanges: shelfChanges),
            highlights: SwiftDataHighlightRepository(container: container, paperChanges: paperChanges),
            bookmarks: SwiftDataBookmarkRepository(container: container, paperChanges: paperChanges)
        )
    }
}

extension StoreOutcome {
    func repositories() throws(PersistenceError) -> RepositorySet {
        switch self {
        case .ready(let container):
            return RepositorySet(container: container)
        case .failed(let error):
            throw error
        }
    }
}
