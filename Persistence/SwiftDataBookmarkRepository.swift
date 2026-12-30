// Bookmark repository facade over SwiftData: at most one bookmark per paper, placed or cleared.
import Foundation
import SwiftData

actor SwiftDataBookmarkRepository: BookmarkRepository {
    private let container: ModelContainer
    private let broadcaster = RepositoryChangeBroadcaster()
    private let paperChanges: RepositoryChangeBroadcaster

    init(container: ModelContainer, paperChanges: RepositoryChangeBroadcaster) {
        self.container = container
        self.paperChanges = paperChanges
    }

    nonisolated var changes: AsyncStream<RepositoryChange> {
        broadcaster.stream()
    }

    func bookmark(for paper: PaperID) throws -> BookmarkSnapshot? {
        try StoreSession(container).paper(paper)?.bookmark?.snapshot
    }

    func place(_ draft: BookmarkDraft, for paper: PaperID) throws -> BookmarkID {
        let session = StoreSession(container)
        let paperModel = try session.requirePaper(paper)
        if let existing = paperModel.bookmark {
            existing.pageIndex = draft.pageIndex
            existing.anchorText = draft.anchorText
            existing.anchorBefore = draft.anchorBefore
            existing.readingMode = draft.readingMode
            existing.datePlaced = .now
            try session.save()
            broadcaster.send(.updated(existing.id))
            paperChanges.send(.updated(paper.rawValue))
            return BookmarkID(existing.id)
        }
        let bookmark = Bookmark(
            paper: nil,
            pageIndex: draft.pageIndex,
            anchorText: draft.anchorText,
            anchorBefore: draft.anchorBefore,
            readingMode: draft.readingMode
        )
        try session.insert(bookmark)
        bookmark.paper = paperModel
        try session.save()
        broadcaster.send(.inserted(bookmark.id))
        paperChanges.send(.updated(paper.rawValue))
        return BookmarkID(bookmark.id)
    }

    func clear(for paper: PaperID) throws {
        let session = StoreSession(container)
        let paperModel = try session.requirePaper(paper)
        guard let bookmark = paperModel.bookmark else { return }
        let bookmarkID = bookmark.id
        paperModel.bookmark = nil
        session.context.delete(bookmark)
        try session.save()
        broadcaster.send(.deleted(bookmarkID))
        paperChanges.send(.updated(paper.rawValue))
    }
}
