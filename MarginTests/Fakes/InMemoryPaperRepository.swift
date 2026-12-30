// Fake paper repository backed by the shared in-memory library.
import Foundation
@testable import Margin

struct InMemoryPaperRepository: PaperRepository {
    let library: InMemoryLibrary

    init(library: InMemoryLibrary = InMemoryLibrary()) {
        self.library = library
    }

    var changes: AsyncStream<RepositoryChange> {
        library.paperChanges.stream()
    }

    func all(sortedBy sort: PaperSort) async throws -> [PaperSnapshot] {
        await library.papers(sortedBy: sort)
    }

    func papers(on shelf: ShelfID) async throws -> [PaperSnapshot] {
        try await library.papers(on: shelf)
    }

    func paper(_ id: PaperID) async throws -> PaperSnapshot? {
        await library.paper(id)
    }

    func insert(_ draft: PaperDraft) async throws -> PaperID {
        try await library.insertPaper(draft)
    }

    func update(_ id: PaperID, _ change: PaperChange) async throws {
        try await library.updatePaper(id, change)
    }

    func delete(_ id: PaperID) async throws {
        try await library.deletePaper(id)
    }
}
