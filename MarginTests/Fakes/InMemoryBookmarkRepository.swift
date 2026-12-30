// Fake bookmark repository backed by the shared in-memory library.
import Foundation
@testable import Margin

struct InMemoryBookmarkRepository: BookmarkRepository {
    let library: InMemoryLibrary

    init(library: InMemoryLibrary = InMemoryLibrary()) {
        self.library = library
    }

    var changes: AsyncStream<RepositoryChange> {
        library.bookmarkChanges.stream()
    }

    func bookmark(for paper: PaperID) async throws -> BookmarkSnapshot? {
        await library.bookmark(for: paper)
    }

    func place(_ draft: BookmarkDraft, for paper: PaperID) async throws -> BookmarkID {
        try await library.placeBookmark(draft, for: paper)
    }

    func clear(for paper: PaperID) async throws {
        try await library.clearBookmark(for: paper)
    }
}
