// Fake highlight repository backed by the shared in-memory library.
import Foundation
@testable import Margin

struct InMemoryHighlightRepository: HighlightRepository {
    let library: InMemoryLibrary

    init(library: InMemoryLibrary = InMemoryLibrary()) {
        self.library = library
    }

    var changes: AsyncStream<RepositoryChange> {
        library.highlightChanges.stream()
    }

    func highlights(for paper: PaperID) async throws -> [HighlightSnapshot] {
        await library.highlights(for: paper)
    }

    func insert(_ draft: HighlightDraft) async throws -> HighlightID {
        try await library.insertHighlight(draft)
    }

    func update(_ id: HighlightID, _ change: HighlightChange) async throws {
        try await library.updateHighlight(id, change)
    }

    func delete(_ id: HighlightID) async throws {
        try await library.deleteHighlight(id)
    }
}
