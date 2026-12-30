// Reader test fakes: failing bookmark and last-opened writes, fixed reference locations and outlines.
import CoreGraphics
import Foundation
@testable import Margin

struct FailingBookmarkRepository: BookmarkRepository {
    func bookmark(for paper: PaperID) async throws -> BookmarkSnapshot? {
        nil
    }

    func place(_ draft: BookmarkDraft, for paper: PaperID) async throws -> BookmarkID {
        throw PersistenceError.notFound(paper.rawValue)
    }

    func clear(for paper: PaperID) async throws {}
}

struct LastOpenedFailingPaperRepository: PaperRepository {
    let wrapped: InMemoryPaperRepository

    var changes: AsyncStream<RepositoryChange> {
        wrapped.changes
    }

    func all(sortedBy sort: PaperSort) async throws -> [PaperSnapshot] {
        try await wrapped.all(sortedBy: sort)
    }

    func papers(on shelf: ShelfID) async throws -> [PaperSnapshot] {
        try await wrapped.papers(on: shelf)
    }

    func paper(_ id: PaperID) async throws -> PaperSnapshot? {
        try await wrapped.paper(id)
    }

    func insert(_ draft: PaperDraft) async throws -> PaperID {
        try await wrapped.insert(draft)
    }

    func update(_ id: PaperID, _ change: PaperChange) async throws {
        if case .lastOpened = change {
            throw PersistenceError.notFound(id.rawValue)
        }
        try await wrapped.update(id, change)
    }

    func delete(_ id: PaperID) async throws {
        try await wrapped.delete(id)
    }
}

struct StubReferenceLocator: ReferenceLocating {
    var location: ReferenceLocation

    func locate(_ mention: ReferenceMention, in document: DocumentHandle) async -> ReferenceLocation {
        location
    }
}

struct StubOutlineProvider: OutlineProviding {
    var entries: [OutlineEntry]

    func outline(for document: DocumentHandle) async -> [OutlineEntry] {
        entries
    }
}

struct FigurePageExtractor: TextExtracting {
    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        let figure = TextBlock(text: "", kind: .figure, bounds: CGRect(x: 40, y: 300, width: 200, height: 150), order: 0)
        return PageText(pageIndex: page, blocks: page == 0 ? [figure] : [], source: .pdfKit)
    }
}
