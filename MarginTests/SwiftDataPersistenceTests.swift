// SwiftData-only tests: unique IDs, cascade and nullify rules in the store, orphan snapshots, store outcome.
import Foundation
import SwiftData
import Testing
@testable import Margin

@Suite struct SwiftDataPersistenceTests {
    private func count<Model: PersistentModel>(_ type: Model.Type, in container: ModelContainer) throws -> Int {
        try ModelContext(container).fetchCount(FetchDescriptor<Model>())
    }

    @Test func aSecondModelWithTheSameIDReplacesTheFirst() throws {
        let container = try ModelContainerFactory.make(inMemory: true)
        let context = ModelContext(container)
        let shared = UUID()

        context.insert(Paper(id: shared, title: "First", metadataSource: .fileName, fileName: "first.pdf"))
        try context.save()
        context.insert(Paper(id: shared, title: "Second", metadataSource: .fileName, fileName: "second.pdf"))
        try context.save()
        let stored = try ModelContext(container).fetch(FetchDescriptor<Paper>())

        #expect(stored.count == 1)
        #expect(stored.first?.id == shared)
        #expect(stored.first?.title == "Second")
    }

    @Test func highlightAndBookmarkIDsAreUniqueInTheStore() throws {
        let container = try ModelContainerFactory.make(inMemory: true)
        let context = ModelContext(container)
        let shared = UUID()

        for quoted in ["one", "two"] {
            context.insert(Highlight(id: shared, paper: nil, quotedText: quoted, textBefore: "", textAfter: "", pageIndex: 0, color: .sage))
            context.insert(Bookmark(id: shared, paper: nil, pageIndex: 0, anchorText: quoted, anchorBefore: "", readingMode: .reflowed))
            context.insert(Shelf(id: shared, name: quoted, sortOrder: 0))
            try context.save()
        }

        #expect(try count(Highlight.self, in: container) == 1)
        #expect(try count(Bookmark.self, in: container) == 1)
        #expect(try count(Shelf.self, in: container) == 1)
    }

    @Test func orphanHighlightAndBookmarkHaveNoSnapshot() throws {
        let container = try ModelContainerFactory.make(inMemory: true)
        let context = ModelContext(container)
        let highlight = Highlight(paper: nil, quotedText: "lost", textBefore: "", textAfter: "", pageIndex: 0, color: .yellow)
        let bookmark = Bookmark(paper: nil, pageIndex: 0, anchorText: "lost", anchorBefore: "", readingMode: .column)
        context.insert(highlight)
        context.insert(bookmark)
        try context.save()

        #expect(highlight.snapshot == nil)
        #expect(bookmark.snapshot == nil)
        #expect(try ModelContext(container).fetch(FetchDescriptor<Highlight>()).first?.snapshot == nil)
        #expect(try ModelContext(container).fetch(FetchDescriptor<Bookmark>()).first?.snapshot == nil)
    }

    @Test func orphansInTheStoreAreNotListedForAnyPaper() async throws {
        let container = try ModelContainerFactory.make(inMemory: true)
        let repos = RepositorySet(container: container)
        let paper = try await repos.papers.insert(.sample())
        let real = try await repos.highlights.insert(.sample(on: paper))
        let context = ModelContext(container)
        context.insert(Highlight(paper: nil, quotedText: "lost", textBefore: "", textAfter: "", pageIndex: 0, color: .yellow))
        try context.save()

        #expect(try count(Highlight.self, in: container) == 2)
        #expect(try await repos.highlights.highlights(for: paper).map(\.id) == [real])
        #expect(try #require(try await repos.papers.paper(paper)).highlightCount == 1)
    }

    @Test func deletingAPaperCascadesToHighlightAndBookmarkRows() async throws {
        let container = try ModelContainerFactory.make(inMemory: true)
        let repos = RepositorySet(container: container)
        let shelf = try await repos.shelves.insert(name: "Ecology")
        let doomed = try await repos.papers.insert(.sample("Doomed", shelves: [shelf]))
        let kept = try await repos.papers.insert(.sample("Kept"))
        for page in 0..<3 {
            _ = try await repos.highlights.insert(.sample(on: doomed, page: page))
        }
        _ = try await repos.highlights.insert(.sample(on: kept))
        _ = try await repos.bookmarks.place(.sample(), for: doomed)

        #expect(try count(Highlight.self, in: container) == 4)
        #expect(try count(Bookmark.self, in: container) == 1)

        try await repos.papers.delete(doomed)

        #expect(try count(Paper.self, in: container) == 1)
        #expect(try count(Highlight.self, in: container) == 1)
        #expect(try count(Bookmark.self, in: container) == 0)
        #expect(try count(Shelf.self, in: container) == 1)
    }

    @Test func deletingAShelfLeavesPaperRowsInPlace() async throws {
        let container = try ModelContainerFactory.make(inMemory: true)
        let repos = RepositorySet(container: container)
        let shelf = try await repos.shelves.insert(name: "Ecology")
        _ = try await repos.papers.insert(.sample("First", shelves: [shelf]))
        _ = try await repos.papers.insert(.sample("Second", shelves: [shelf]))

        try await repos.shelves.delete(shelf)

        #expect(try count(Shelf.self, in: container) == 0)
        #expect(try count(Paper.self, in: container) == 2)
    }

    @Test func clearingABookmarkRemovesItsRow() async throws {
        let container = try ModelContainerFactory.make(inMemory: true)
        let repos = RepositorySet(container: container)
        let paper = try await repos.papers.insert(.sample())
        _ = try await repos.bookmarks.place(.sample(page: 1), for: paper)
        _ = try await repos.bookmarks.place(.sample(page: 2), for: paper)

        #expect(try count(Bookmark.self, in: container) == 1)

        try await repos.bookmarks.clear(for: paper)

        #expect(try count(Bookmark.self, in: container) == 0)
    }

    @Test func aSecondRepositorySetSeesTheSameStore() async throws {
        let container = try ModelContainerFactory.make(inMemory: true)
        let writer = RepositorySet(container: container)
        let shelf = try await writer.shelves.insert(name: "Ecology")
        let paper = try await writer.papers.insert(.sample(shelves: [shelf]))
        _ = try await writer.highlights.insert(.sample(on: paper))

        let reader = RepositorySet(container: container)
        let snapshot = try #require(try await reader.papers.paper(paper))

        #expect(snapshot.shelfIDs == [shelf])
        #expect(snapshot.highlightCount == 1)
        #expect(try await reader.shelves.all().map(\.paperCount) == [1])
    }

    @Test func concurrentInsertsAllLand() async throws {
        let repos = RepositorySet(container: try ModelContainerFactory.make(inMemory: true))
        let paper = try await repos.papers.insert(.sample())

        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<20 {
                group.addTask {
                    _ = try await repos.papers.insert(.sample("Paper \(index)"))
                    _ = try await repos.highlights.insert(.sample(on: paper, page: index))
                }
            }
            try await group.waitForAll()
        }

        #expect(try await repos.papers.all(sortedBy: .title).count == 21)
        #expect(Set(try await repos.highlights.highlights(for: paper).map(\.id)).count == 20)
    }

    @Test func storeOutcomeBuildsRepositoriesOrRethrowsItsFailure() async throws {
        let ready = StoreOutcome.ready(try ModelContainerFactory.make(inMemory: true))
        let repos = try ready.repositories()
        _ = try await repos.papers.insert(.sample())

        #expect(try await repos.papers.all(sortedBy: .title).count == 1)
        #expect(throws: PersistenceError.containerUnavailable) {
            try StoreOutcome.failed(.containerUnavailable).repositories()
        }
    }

    @Test func insertingAPaperWithAnExistingIDThrowsAndKeepsTheFirstRow() throws {
        let container = try ModelContainerFactory.make(inMemory: true)
        let shared = UUID()
        let first = StoreSession(container)
        try first.insert(Paper(id: shared, title: "First", metadataSource: .fileName, fileName: "first.pdf"))
        try first.save()

        let second = StoreSession(container)
        #expect(throws: PersistenceError.duplicate(shared)) {
            try second.insert(Paper(id: shared, title: "Second", metadataSource: .fileName, fileName: "second.pdf"))
        }
        try second.save()
        let stored = try ModelContext(container).fetch(FetchDescriptor<Paper>())

        #expect(stored.map(\.title) == ["First"])
    }

    @Test func insertingAShelfHighlightOrBookmarkWithAnExistingIDThrows() throws {
        let container = try ModelContainerFactory.make(inMemory: true)
        let shared = UUID()
        let first = StoreSession(container)
        try first.insert(Shelf(id: shared, name: "First", sortOrder: 0))
        try first.insert(Highlight(id: shared, paper: nil, quotedText: "First", textBefore: "", textAfter: "", pageIndex: 0, color: .sage))
        try first.insert(Bookmark(id: shared, paper: nil, pageIndex: 0, anchorText: "First", anchorBefore: "", readingMode: .reflowed))
        try first.save()

        let second = StoreSession(container)
        #expect(throws: PersistenceError.duplicate(shared)) {
            try second.insert(Shelf(id: shared, name: "Second", sortOrder: 1))
        }
        #expect(throws: PersistenceError.duplicate(shared)) {
            try second.insert(Highlight(id: shared, paper: nil, quotedText: "Second", textBefore: "", textAfter: "", pageIndex: 0, color: .sky))
        }
        #expect(throws: PersistenceError.duplicate(shared)) {
            try second.insert(Bookmark(id: shared, paper: nil, pageIndex: 1, anchorText: "Second", anchorBefore: "", readingMode: .column))
        }
        try second.save()
        let context = ModelContext(container)

        #expect(try context.fetch(FetchDescriptor<Shelf>()).map(\.name) == ["First"])
        #expect(try context.fetch(FetchDescriptor<Highlight>()).map(\.quotedText) == ["First"])
        #expect(try context.fetch(FetchDescriptor<Bookmark>()).map(\.anchorText) == ["First"])
    }

    @Test func aDuplicateInsertedBeforeSavingIsAlsoRejected() throws {
        let container = try ModelContainerFactory.make(inMemory: true)
        let shared = UUID()
        let session = StoreSession(container)
        try session.insert(Shelf(id: shared, name: "First", sortOrder: 0))

        #expect(throws: PersistenceError.duplicate(shared)) {
            try session.insert(Shelf(id: shared, name: "Second", sortOrder: 1))
        }
    }
}
