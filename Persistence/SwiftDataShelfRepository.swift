// Shelf repository facade over SwiftData: ordered shelves and the many-to-many link to papers.
import Foundation
import SwiftData

actor SwiftDataShelfRepository: ShelfRepository {
    private let container: ModelContainer
    private let broadcaster: RepositoryChangeBroadcaster
    private let paperChanges: RepositoryChangeBroadcaster

    init(container: ModelContainer, paperChanges: RepositoryChangeBroadcaster, shelfChanges: RepositoryChangeBroadcaster) {
        self.container = container
        self.paperChanges = paperChanges
        self.broadcaster = shelfChanges
    }

    nonisolated var changes: AsyncStream<RepositoryChange> {
        broadcaster.stream()
    }

    func all() throws -> [ShelfSnapshot] {
        try ordered(StoreSession(container).allShelves()).map(\.snapshot)
    }

    func insert(name: String) throws -> ShelfID {
        let session = StoreSession(container)
        let lastOrder = try session.allShelves().map(\.sortOrder).max() ?? -1
        let shelf = Shelf(name: name, sortOrder: lastOrder + 1)
        try session.insert(shelf)
        try session.save()
        broadcaster.send(.inserted(shelf.id))
        return ShelfID(shelf.id)
    }

    func rename(_ id: ShelfID, to name: String) throws {
        let session = StoreSession(container)
        try session.requireShelf(id).name = name
        try session.save()
        broadcaster.send(.updated(id.rawValue))
    }

    func reorder(_ ids: [ShelfID]) throws {
        let session = StoreSession(container)
        let listed = try ids.map(session.requireShelf)
        let listedIDs = Set(listed.map(\.id))
        let unlisted = try ordered(session.allShelves()).filter { !listedIDs.contains($0.id) }
        for (index, shelf) in (listed + unlisted).enumerated() {
            shelf.sortOrder = index
        }
        try session.save()
        for id in ids {
            broadcaster.send(.updated(id.rawValue))
        }
    }

    func delete(_ id: ShelfID) throws {
        let session = StoreSession(container)
        let shelf = try session.requireShelf(id)
        let paperIDs = shelf.papers.map(\.id)
        shelf.papers = []
        session.context.delete(shelf)
        try session.save()
        broadcaster.send(.deleted(id.rawValue))
        for paperID in paperIDs {
            paperChanges.send(.updated(paperID))
        }
    }

    func add(paper: PaperID, to shelf: ShelfID) throws {
        let session = StoreSession(container)
        let shelfModel = try session.requireShelf(shelf)
        let paperModel = try session.requirePaper(paper)
        guard !shelfModel.papers.contains(where: { $0.id == paperModel.id }) else { return }
        shelfModel.papers.append(paperModel)
        try session.save()
        broadcaster.send(.updated(shelf.rawValue))
        paperChanges.send(.updated(paper.rawValue))
    }

    func remove(paper: PaperID, from shelf: ShelfID) throws {
        let session = StoreSession(container)
        let shelfModel = try session.requireShelf(shelf)
        _ = try session.requirePaper(paper)
        guard shelfModel.papers.contains(where: { $0.id == paper.rawValue }) else { return }
        shelfModel.papers.removeAll { $0.id == paper.rawValue }
        try session.save()
        broadcaster.send(.updated(shelf.rawValue))
        paperChanges.send(.updated(paper.rawValue))
    }

    private func ordered(_ shelves: [Shelf]) -> [Shelf] {
        shelves.sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
    }
}
