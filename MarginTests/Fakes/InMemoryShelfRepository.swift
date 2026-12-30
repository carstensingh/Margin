// Fake shelf repository backed by the shared in-memory library.
import Foundation
@testable import Margin

struct InMemoryShelfRepository: ShelfRepository {
    let library: InMemoryLibrary

    init(library: InMemoryLibrary = InMemoryLibrary()) {
        self.library = library
    }

    var changes: AsyncStream<RepositoryChange> {
        library.shelfChanges.stream()
    }

    func all() async throws -> [ShelfSnapshot] {
        await library.allShelves()
    }

    func insert(name: String) async throws -> ShelfID {
        await library.insertShelf(name: name)
    }

    func rename(_ id: ShelfID, to name: String) async throws {
        try await library.renameShelf(id, to: name)
    }

    func reorder(_ ids: [ShelfID]) async throws {
        try await library.reorderShelves(ids)
    }

    func delete(_ id: ShelfID) async throws {
        try await library.deleteShelf(id)
    }

    func add(paper: PaperID, to shelf: ShelfID) async throws {
        try await library.add(paper: paper, to: shelf)
    }

    func remove(paper: PaperID, from shelf: ShelfID) async throws {
        try await library.remove(paper: paper, from: shelf)
    }
}
