// Repository facades over SwiftData; the only seam through which view models and services reach storage.
import Foundation

protocol PaperRepository: Sendable {
    func all(sortedBy sort: PaperSort) async throws -> [PaperSnapshot]
    func papers(on shelf: ShelfID) async throws -> [PaperSnapshot]
    func paper(_ id: PaperID) async throws -> PaperSnapshot?
    func insert(_ draft: PaperDraft) async throws -> PaperID
    func update(_ id: PaperID, _ change: PaperChange) async throws
    func delete(_ id: PaperID) async throws
    var changes: AsyncStream<RepositoryChange> { get }
}

protocol ShelfRepository: Sendable {
    func all() async throws -> [ShelfSnapshot]
    func insert(name: String) async throws -> ShelfID
    func rename(_ id: ShelfID, to name: String) async throws
    func reorder(_ ids: [ShelfID]) async throws
    func delete(_ id: ShelfID) async throws
    func add(paper: PaperID, to shelf: ShelfID) async throws
    func remove(paper: PaperID, from shelf: ShelfID) async throws
    var changes: AsyncStream<RepositoryChange> { get }
}

protocol HighlightRepository: Sendable {
    func highlights(for paper: PaperID) async throws -> [HighlightSnapshot]
    func insert(_ draft: HighlightDraft) async throws -> HighlightID
    func update(_ id: HighlightID, _ change: HighlightChange) async throws
    func delete(_ id: HighlightID) async throws
    var changes: AsyncStream<RepositoryChange> { get }
}

protocol BookmarkRepository: Sendable {
    func bookmark(for paper: PaperID) async throws -> BookmarkSnapshot?
    func place(_ draft: BookmarkDraft, for paper: PaperID) async throws -> BookmarkID
    func clear(for paper: PaperID) async throws
    var changes: AsyncStream<RepositoryChange> { get }
}

extension BookmarkRepository {
    var changes: AsyncStream<RepositoryChange> {
        AsyncStream { $0.finish() }
    }
}
