// Repository behaviour tests run against both real in-memory SwiftData and the in-memory fakes.
import Foundation
import Testing
@testable import Margin

@Suite struct RepositoryContractTests {
    @Test(arguments: RepositoryBackend.allCases)
    func insertedPaperIsReturnedAsSnapshot(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let id = try await repos.papers.insert(.sample("Seed dispersal"))

        let paper = try #require(try await repos.papers.paper(id))

        #expect(paper.id == id)
        #expect(paper.title == "Seed dispersal")
        #expect(paper.authors == ["A. Author"])
        #expect(paper.year == 2021)
        #expect(paper.doi == "10.1000/example")
        #expect(paper.metadataSource == .crossref)
        #expect(paper.fileName == "Seed dispersal.pdf")
        #expect(paper.preferredReadingMode == .reflowed)
        #expect(paper.shelfIDs.isEmpty)
        #expect(paper.highlightCount == 0)
        #expect(!paper.hasBookmark)
    }

    @Test(arguments: RepositoryBackend.allCases)
    func everyInsertGetsItsOwnID(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        var paperIDs: Set<PaperID> = []
        var highlightIDs: Set<HighlightID> = []
        var shelfIDs: Set<ShelfID> = []
        for index in 0..<5 {
            let paper = try await repos.papers.insert(.sample("Paper \(index)"))
            paperIDs.insert(paper)
            highlightIDs.insert(try await repos.highlights.insert(.sample(on: paper)))
            shelfIDs.insert(try await repos.shelves.insert(name: "Shelf \(index)"))
        }

        #expect(paperIDs.count == 5)
        #expect(highlightIDs.count == 5)
        #expect(shelfIDs.count == 5)
        #expect(try await repos.papers.all(sortedBy: .title).count == 5)
    }

    @Test(arguments: RepositoryBackend.allCases)
    func unknownPaperReadsAsNothing(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let unknown = PaperID()

        #expect(try await repos.papers.paper(unknown) == nil)
        #expect(try await repos.highlights.highlights(for: unknown).isEmpty)
        #expect(try await repos.bookmarks.bookmark(for: unknown) == nil)
    }

    @Test(arguments: RepositoryBackend.allCases)
    func writesToUnknownEntitiesThrowNotFound(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let paper = PaperID()
        let shelf = ShelfID()
        let highlight = HighlightID()

        await #expect(throws: PersistenceError.notFound(paper.rawValue)) {
            try await repos.papers.update(paper, .lastOpened(.now))
        }
        await #expect(throws: PersistenceError.notFound(paper.rawValue)) {
            try await repos.papers.delete(paper)
        }
        await #expect(throws: PersistenceError.notFound(shelf.rawValue)) {
            try await repos.papers.insert(.sample(shelves: [shelf]))
        }
        await #expect(throws: PersistenceError.notFound(shelf.rawValue)) {
            try await repos.papers.papers(on: shelf)
        }
        await #expect(throws: PersistenceError.notFound(shelf.rawValue)) {
            try await repos.shelves.rename(shelf, to: "Name")
        }
        await #expect(throws: PersistenceError.notFound(paper.rawValue)) {
            try await repos.highlights.insert(.sample(on: paper))
        }
        await #expect(throws: PersistenceError.notFound(highlight.rawValue)) {
            try await repos.highlights.update(highlight, .note("Note"))
        }
        await #expect(throws: PersistenceError.notFound(paper.rawValue)) {
            try await repos.bookmarks.place(.sample(), for: paper)
        }
        #expect(try await repos.papers.all(sortedBy: .title).isEmpty)
    }

    @Test(arguments: RepositoryBackend.allCases)
    func papersSortByDateAddedTitleAndLastOpened(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let beta = try await repos.papers.insert(.sample("beta"))
        let alpha = try await repos.papers.insert(.sample("Alpha"))
        let gamma = try await repos.papers.insert(.sample("Gamma 10"))
        let gammaTwo = try await repos.papers.insert(.sample("Gamma 2"))
        try await repos.papers.update(beta, .lastOpened(Date(timeIntervalSince1970: 200)))
        try await repos.papers.update(gamma, .lastOpened(Date(timeIntervalSince1970: 300)))

        #expect(try await repos.papers.all(sortedBy: .dateAdded).map(\.id) == [gammaTwo, gamma, alpha, beta])
        #expect(try await repos.papers.all(sortedBy: .title).map(\.id) == [alpha, beta, gammaTwo, gamma])
        #expect(try await repos.papers.all(sortedBy: .lastOpened).map(\.id) == [gamma, beta, gammaTwo, alpha])
    }

    @Test(arguments: RepositoryBackend.allCases)
    func paperSitsOnManyShelvesAndShelfHoldsManyPapers(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let ecology = try await repos.shelves.insert(name: "Ecology")
        let methods = try await repos.shelves.insert(name: "Methods")
        let first = try await repos.papers.insert(.sample("First"))
        let second = try await repos.papers.insert(.sample("Second"))

        try await repos.shelves.add(paper: first, to: ecology)
        try await repos.shelves.add(paper: first, to: methods)
        try await repos.shelves.add(paper: second, to: ecology)
        try await repos.shelves.add(paper: second, to: ecology)

        #expect(Set(try #require(try await repos.papers.paper(first)).shelfIDs) == [ecology, methods])
        #expect(try #require(try await repos.papers.paper(second)).shelfIDs == [ecology])
        #expect(Set(try await repos.papers.papers(on: ecology).map(\.id)) == [first, second])
        #expect(try await repos.papers.papers(on: methods).map(\.id) == [first])
        #expect(try await repos.shelves.all().map(\.paperCount) == [2, 1])

        try await repos.shelves.remove(paper: first, from: ecology)
        try await repos.shelves.remove(paper: first, from: ecology)

        #expect(try #require(try await repos.papers.paper(first)).shelfIDs == [methods])
        #expect(try await repos.papers.papers(on: ecology).map(\.id) == [second])
        #expect(try await repos.shelves.all().map(\.paperCount) == [1, 1])
        #expect(try await repos.papers.all(sortedBy: .title).count == 2)
    }

    @Test(arguments: RepositoryBackend.allCases)
    func shelvesCanBeSetOnInsertAndReplaced(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let ecology = try await repos.shelves.insert(name: "Ecology")
        let methods = try await repos.shelves.insert(name: "Methods")
        let paper = try await repos.papers.insert(.sample(shelves: [ecology]))

        #expect(try #require(try await repos.papers.paper(paper)).shelfIDs == [ecology])

        try await repos.papers.update(paper, .shelves([methods]))

        #expect(try #require(try await repos.papers.paper(paper)).shelfIDs == [methods])
        #expect(try await repos.papers.papers(on: ecology).isEmpty)

        try await repos.papers.update(paper, .shelves([]))

        #expect(try #require(try await repos.papers.paper(paper)).shelfIDs.isEmpty)
    }

    @Test(arguments: RepositoryBackend.allCases)
    func deletingAShelfKeepsItsPapers(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let ecology = try await repos.shelves.insert(name: "Ecology")
        let methods = try await repos.shelves.insert(name: "Methods")
        let paper = try await repos.papers.insert(.sample(shelves: [ecology, methods]))

        try await repos.shelves.delete(ecology)

        #expect(try await repos.shelves.all().map(\.id) == [methods])
        #expect(try #require(try await repos.papers.paper(paper)).shelfIDs == [methods])
        await #expect(throws: PersistenceError.notFound(ecology.rawValue)) {
            try await repos.shelves.delete(ecology)
        }
    }

    @Test(arguments: RepositoryBackend.allCases)
    func shelvesKeepInsertOrderAndCanBeRenamedAndReordered(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let first = try await repos.shelves.insert(name: "Zoology")
        let second = try await repos.shelves.insert(name: "Botany")
        let third = try await repos.shelves.insert(name: "Methods")

        #expect(try await repos.shelves.all().map(\.id) == [first, second, third])

        try await repos.shelves.rename(second, to: "Plants")
        try await repos.shelves.reorder([third, first])
        let shelves = try await repos.shelves.all()

        #expect(shelves.map(\.id) == [third, first, second])
        #expect(shelves.map(\.name) == ["Methods", "Zoology", "Plants"])
        #expect(shelves.map(\.sortOrder) == [0, 1, 2])
    }

    @Test(arguments: RepositoryBackend.allCases)
    func deletingAPaperRemovesItsHighlightsAndBookmark(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let shelf = try await repos.shelves.insert(name: "Ecology")
        let doomed = try await repos.papers.insert(.sample("Doomed", shelves: [shelf]))
        let kept = try await repos.papers.insert(.sample("Kept", shelves: [shelf]))
        let doomedHighlight = try await repos.highlights.insert(.sample(on: doomed))
        _ = try await repos.highlights.insert(.sample(on: doomed, page: 2))
        let keptHighlight = try await repos.highlights.insert(.sample(on: kept))
        _ = try await repos.bookmarks.place(.sample(), for: doomed)
        _ = try await repos.bookmarks.place(.sample(), for: kept)

        try await repos.papers.delete(doomed)

        #expect(try await repos.papers.paper(doomed) == nil)
        #expect(try await repos.highlights.highlights(for: doomed).isEmpty)
        #expect(try await repos.bookmarks.bookmark(for: doomed) == nil)
        await #expect(throws: PersistenceError.notFound(doomedHighlight.rawValue)) {
            try await repos.highlights.update(doomedHighlight, .note("Late"))
        }
        #expect(try await repos.highlights.highlights(for: kept).map(\.id) == [keptHighlight])
        #expect(try await repos.bookmarks.bookmark(for: kept) != nil)
        #expect(try await repos.shelves.all().map(\.paperCount) == [1])
    }

    @Test(arguments: RepositoryBackend.allCases)
    func highlightsAreListedInPageOrderWithTheirAnchor(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let paper = try await repos.papers.insert(.sample())
        let late = try await repos.highlights.insert(.sample(on: paper, page: 7, quoted: "late"))
        let early = try await repos.highlights.insert(.sample(on: paper, page: 1, quoted: "early"))
        let alsoEarly = try await repos.highlights.insert(.sample(on: paper, page: 1, quoted: "also early"))

        let highlights = try await repos.highlights.highlights(for: paper)

        #expect(highlights.map(\.id) == [early, alsoEarly, late])
        #expect(highlights[0].anchor == TextAnchor(quoted: "early", before: "of the", after: "must be", pageIndex: 1))
        #expect(highlights[0].paperID == paper)
        #expect(highlights[0].section == "Introduction")
        #expect(highlights[0].color == .yellow)
        #expect(highlights[0].dateCreated == highlights[0].dateModified)
        #expect(try #require(try await repos.papers.paper(paper)).highlightCount == 3)
    }

    @Test(arguments: RepositoryBackend.allCases)
    func editingAHighlightUpdatesItsModifiedDate(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let paper = try await repos.papers.insert(.sample())
        let id = try await repos.highlights.insert(.sample(on: paper))
        let created = try #require(try await repos.highlights.highlights(for: paper).first)

        try await repos.highlights.update(id, .note("Check this"))
        try await repos.highlights.update(id, .section("Methods"))
        try await repos.highlights.update(id, .color(.sky))
        let edited = try #require(try await repos.highlights.highlights(for: paper).first)

        #expect(edited.note == "Check this")
        #expect(edited.section == "Methods")
        #expect(edited.color == .sky)
        #expect(edited.dateCreated == created.dateCreated)
        #expect(edited.dateModified > created.dateModified)

        try await repos.highlights.update(id, .note(nil))
        try await repos.highlights.delete(id)

        #expect(try await repos.highlights.highlights(for: paper).isEmpty)
        #expect(try #require(try await repos.papers.paper(paper)).highlightCount == 0)
    }

    @Test(arguments: RepositoryBackend.allCases)
    func aPaperHasAtMostOneBookmark(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let paper = try await repos.papers.insert(.sample())

        let first = try await repos.bookmarks.place(.sample(page: 3), for: paper)
        let second = try await repos.bookmarks.place(
            BookmarkDraft(pageIndex: 9, anchorText: "Later text", anchorBefore: "before it", readingMode: .column),
            for: paper
        )
        let bookmark = try #require(try await repos.bookmarks.bookmark(for: paper))

        #expect(first == second)
        #expect(bookmark.id == first)
        #expect(bookmark.paperID == paper)
        #expect(bookmark.pageIndex == 9)
        #expect(bookmark.anchorText == "Later text")
        #expect(bookmark.anchorBefore == "before it")
        #expect(bookmark.readingMode == .column)
        #expect(try #require(try await repos.papers.paper(paper)).hasBookmark)

        try await repos.bookmarks.clear(for: paper)
        try await repos.bookmarks.clear(for: paper)

        #expect(try await repos.bookmarks.bookmark(for: paper) == nil)
        #expect(try #require(try await repos.papers.paper(paper)).hasBookmark == false)
    }

    @Test(arguments: RepositoryBackend.allCases)
    func lookupMetadataFillsDetailsButNeverOverwritesEdits(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        var draft = PaperDraft.sample("paper-file")
        draft.metadataSource = .fileName
        draft.authors = []
        let id = try await repos.papers.insert(draft)
        let lookup = PaperMetadata(title: "Real Title", authors: ["B. Writer"], journal: "Journal", year: 2020, source: .crossref)

        try await repos.papers.update(id, .metadata(lookup))
        let filled = try #require(try await repos.papers.paper(id))

        #expect(filled.title == "Real Title")
        #expect(filled.authors == ["B. Writer"])
        #expect(filled.journal == "Journal")
        #expect(filled.year == 2020)
        #expect(filled.metadataSource == .crossref)

        try await repos.papers.update(id, .metadata(PaperMetadata(title: nil, authors: [], journal: nil, year: nil, source: .pdfAttributes)))
        #expect(try #require(try await repos.papers.paper(id)) == filled)

        try await repos.papers.update(id, .metadata(PaperMetadata(title: "", authors: [], journal: "", year: 2022, source: .pdfAttributes)))
        let partial = try #require(try await repos.papers.paper(id))
        #expect(partial.title == "Real Title")
        #expect(partial.authors == ["B. Writer"])
        #expect(partial.journal == "Journal")
        #expect(partial.year == 2022)
        #expect(partial.metadataSource == .pdfAttributes)

        try await repos.papers.update(id, .metadata(PaperMetadata(title: nil, authors: ["C. Other"], journal: nil, year: nil, source: .crossref)))
        let authorsOnly = try #require(try await repos.papers.paper(id))
        #expect(authorsOnly.title == "Real Title")
        #expect(authorsOnly.authors == ["C. Other"])
        #expect(authorsOnly.journal == "Journal")
        #expect(authorsOnly.year == 2022)

        let doiOnly = PaperDetailsChange(
            title: authorsOnly.title,
            authors: authorsOnly.authors,
            journal: authorsOnly.journal,
            year: authorsOnly.year,
            doi: "10.1234/by-hand"
        )
        try await repos.papers.update(id, .details(doiOnly))
        let handDOI = try #require(try await repos.papers.paper(id))
        #expect(handDOI.doi == "10.1234/by-hand")
        #expect(handDOI.metadataSource == .crossref)

        let edit = PaperDetailsChange(title: "My Title", authors: ["Me"], journal: nil, year: 1999, doi: "10.1/mine")
        try await repos.papers.update(id, .details(edit))
        try await repos.papers.update(id, .metadata(lookup))
        let edited = try #require(try await repos.papers.paper(id))

        #expect(edited.title == "My Title")
        #expect(edited.authors == ["Me"])
        #expect(edited.journal == nil)
        #expect(edited.year == 1999)
        #expect(edited.doi == "10.1/mine")
        #expect(edited.metadataSource == .edited)
    }

    @Test(arguments: RepositoryBackend.allCases)
    func readingModeAndLastOpenedAreStored(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let id = try await repos.papers.insert(.sample())
        let opened = Date(timeIntervalSince1970: 1_000)

        try await repos.papers.update(id, .preferredReadingMode(.column))
        try await repos.papers.update(id, .lastOpened(opened))
        let paper = try #require(try await repos.papers.paper(id))

        #expect(paper.preferredReadingMode == .column)
        #expect(paper.lastOpened == opened)
    }

    @Test(arguments: RepositoryBackend.allCases)
    func everySubscriberReceivesPaperChanges(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        var first = repos.papers.changes.makeAsyncIterator()
        var second = repos.papers.changes.makeAsyncIterator()

        let id = try await repos.papers.insert(.sample())
        try await repos.papers.update(id, .lastOpened(.now))
        try await repos.papers.delete(id)
        let expected: [RepositoryChange] = [.inserted(id.rawValue), .updated(id.rawValue), .deleted(id.rawValue)]

        #expect(await [first.next(), first.next(), first.next()] == expected)
        #expect(await [second.next(), second.next(), second.next()] == expected)
    }

    @Test(arguments: RepositoryBackend.allCases)
    func shelfAndHighlightChangesAreAnnounced(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        var shelfChanges = repos.shelves.changes.makeAsyncIterator()
        var highlightChanges = repos.highlights.changes.makeAsyncIterator()
        let paper = try await repos.papers.insert(.sample())

        let shelf = try await repos.shelves.insert(name: "Ecology")
        try await repos.shelves.add(paper: paper, to: shelf)
        try await repos.shelves.delete(shelf)
        let highlight = try await repos.highlights.insert(.sample(on: paper))
        try await repos.highlights.update(highlight, .color(.rose))
        try await repos.highlights.delete(highlight)

        #expect(await [shelfChanges.next(), shelfChanges.next(), shelfChanges.next()]
            == [.inserted(shelf.rawValue), .updated(shelf.rawValue), .deleted(shelf.rawValue)])
        #expect(await [highlightChanges.next(), highlightChanges.next(), highlightChanges.next()]
            == [.inserted(highlight.rawValue), .updated(highlight.rawValue), .deleted(highlight.rawValue)])
    }

    @Test(arguments: RepositoryBackend.allCases)
    func shelfMembershipChangesAreAnnouncedOnThePaperStream(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let shelf = try await repos.shelves.insert(name: "Ecology")
        let other = try await repos.shelves.insert(name: "Methods")
        let first = try await repos.papers.insert(.sample("First"))
        let second = try await repos.papers.insert(.sample("Second", shelves: [other]))
        var changes = repos.papers.changes.makeAsyncIterator()

        try await repos.shelves.add(paper: first, to: shelf)
        try await repos.shelves.add(paper: first, to: shelf)
        try await repos.shelves.rename(shelf, to: "Field ecology")
        try await repos.shelves.reorder([other, shelf])
        try await repos.shelves.remove(paper: first, from: shelf)
        try await repos.shelves.remove(paper: first, from: shelf)
        try await repos.shelves.delete(other)
        let sentinel = try await repos.papers.insert(.sample("Sentinel"))

        #expect(await [changes.next(), changes.next(), changes.next(), changes.next()]
            == [.updated(first.rawValue), .updated(first.rawValue), .updated(second.rawValue), .inserted(sentinel.rawValue)])
    }

    @Test(arguments: RepositoryBackend.allCases)
    func deletingAShelfAnnouncesEveryPaperThatWasOnIt(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let shelf = try await repos.shelves.insert(name: "Ecology")
        let first = try await repos.papers.insert(.sample("First", shelves: [shelf]))
        let second = try await repos.papers.insert(.sample("Second", shelves: [shelf]))
        _ = try await repos.papers.insert(.sample("Unshelved"))
        var changes = repos.papers.changes.makeAsyncIterator()

        try await repos.shelves.delete(shelf)
        let sentinel = try await repos.papers.insert(.sample("Sentinel"))
        let announced = await [changes.next(), changes.next()]

        #expect(announced.contains(.updated(first.rawValue)))
        #expect(announced.contains(.updated(second.rawValue)))
        #expect(await changes.next() == .inserted(sentinel.rawValue))
    }

    @Test(arguments: RepositoryBackend.allCases)
    func highlightInsertAndDeleteAreAnnouncedOnThePaperStream(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let paper = try await repos.papers.insert(.sample())
        let bystander = try await repos.papers.insert(.sample("Bystander"))
        var changes = repos.papers.changes.makeAsyncIterator()

        let highlight = try await repos.highlights.insert(.sample(on: paper))
        _ = try await repos.highlights.insert(.sample(on: bystander))
        try await repos.highlights.delete(highlight)
        let sentinel = try await repos.papers.insert(.sample("Sentinel"))

        #expect(await [changes.next(), changes.next(), changes.next(), changes.next()]
            == [.updated(paper.rawValue), .updated(bystander.rawValue), .updated(paper.rawValue), .inserted(sentinel.rawValue)])
    }

    @Test(arguments: RepositoryBackend.allCases)
    func highlightNoteEditIsAnnouncedOnThePaperStream(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let paper = try await repos.papers.insert(.sample())
        let highlight = try await repos.highlights.insert(.sample(on: paper))
        var changes = repos.papers.changes.makeAsyncIterator()

        try await repos.highlights.update(highlight, .note("Note"))
        try await repos.highlights.update(highlight, .note(nil))
        let sentinel = try await repos.papers.insert(.sample("Sentinel"))

        #expect(await [changes.next(), changes.next(), changes.next()]
            == [.updated(paper.rawValue), .updated(paper.rawValue), .inserted(sentinel.rawValue)])
    }

    @Test(arguments: RepositoryBackend.allCases)
    func highlightSectionEditIsAnnouncedOnThePaperStream(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let paper = try await repos.papers.insert(.sample())
        let highlight = try await repos.highlights.insert(.sample(on: paper))
        var changes = repos.papers.changes.makeAsyncIterator()

        try await repos.highlights.update(highlight, .section("Methods"))
        let sentinel = try await repos.papers.insert(.sample("Sentinel"))

        #expect(await [changes.next(), changes.next()] == [.updated(paper.rawValue), .inserted(sentinel.rawValue)])
    }

    @Test(arguments: RepositoryBackend.allCases)
    func highlightColorEditIsAnnouncedOnThePaperStream(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let paper = try await repos.papers.insert(.sample())
        let highlight = try await repos.highlights.insert(.sample(on: paper))
        var changes = repos.papers.changes.makeAsyncIterator()

        try await repos.highlights.update(highlight, .color(.sage))
        let sentinel = try await repos.papers.insert(.sample("Sentinel"))

        #expect(await [changes.next(), changes.next()] == [.updated(paper.rawValue), .inserted(sentinel.rawValue)])
    }

    @Test(arguments: RepositoryBackend.allCases)
    func aFailedHighlightEditAnnouncesNothing(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        var changes = repos.papers.changes.makeAsyncIterator()
        let highlight = HighlightID()
        let paper = PaperID()

        await #expect(throws: PersistenceError.notFound(highlight.rawValue)) {
            try await repos.highlights.update(highlight, .note("Note"))
        }
        await #expect(throws: PersistenceError.notFound(paper.rawValue)) {
            try await repos.bookmarks.place(.sample(), for: paper)
        }
        let sentinel = try await repos.papers.insert(.sample("Sentinel"))

        #expect(await changes.next() == .inserted(sentinel.rawValue))
    }

    @Test(arguments: RepositoryBackend.allCases)
    func placingReplacingAndClearingABookmarkIsAnnouncedOnThePaperStream(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let paper = try await repos.papers.insert(.sample())
        var changes = repos.papers.changes.makeAsyncIterator()

        _ = try await repos.bookmarks.place(.sample(page: 1), for: paper)
        _ = try await repos.bookmarks.place(.sample(page: 2), for: paper)
        try await repos.bookmarks.clear(for: paper)
        try await repos.bookmarks.clear(for: paper)
        let sentinel = try await repos.papers.insert(.sample("Sentinel"))

        #expect(await [changes.next(), changes.next(), changes.next(), changes.next()]
            == [.updated(paper.rawValue), .updated(paper.rawValue), .updated(paper.rawValue), .inserted(sentinel.rawValue)])
    }

    @Test(arguments: RepositoryBackend.allCases)
    func bookmarkChangesAreAnnouncedOnTheBookmarkStream(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let paper = try await repos.papers.insert(.sample())
        var changes = repos.bookmarks.changes.makeAsyncIterator()

        let bookmark = try await repos.bookmarks.place(.sample(page: 1), for: paper)
        _ = try await repos.bookmarks.place(.sample(page: 2), for: paper)
        try await repos.bookmarks.clear(for: paper)
        try await repos.bookmarks.clear(for: paper)
        let next = try await repos.bookmarks.place(.sample(page: 3), for: paper)

        #expect(next != bookmark)
        #expect(await [changes.next(), changes.next(), changes.next(), changes.next()]
            == [.inserted(bookmark.rawValue), .updated(bookmark.rawValue), .deleted(bookmark.rawValue), .inserted(next.rawValue)])
    }

    @Test(arguments: RepositoryBackend.allCases)
    func deletingAPaperAnnouncesOnlyItsDeletionOnThePaperStream(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let shelf = try await repos.shelves.insert(name: "Ecology")
        let paper = try await repos.papers.insert(.sample(shelves: [shelf]))
        _ = try await repos.highlights.insert(.sample(on: paper))
        _ = try await repos.bookmarks.place(.sample(), for: paper)
        var changes = repos.papers.changes.makeAsyncIterator()

        try await repos.papers.delete(paper)
        let sentinel = try await repos.papers.insert(.sample("Sentinel"))

        #expect(await [changes.next(), changes.next()] == [.deleted(paper.rawValue), .inserted(sentinel.rawValue)])
    }

    @Test(arguments: RepositoryBackend.allCases)
    func insertingAPaperOnShelvesIsAnnouncedOnTheShelfStream(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let ecology = try await repos.shelves.insert(name: "Ecology")
        let methods = try await repos.shelves.insert(name: "Methods")
        var changes = repos.shelves.changes.makeAsyncIterator()

        _ = try await repos.papers.insert(.sample("Unshelved"))
        _ = try await repos.papers.insert(.sample("Shelved", shelves: [ecology, methods]))
        let sentinel = try await repos.shelves.insert(name: "Sentinel")

        #expect(await [changes.next(), changes.next(), changes.next()]
            == [.updated(ecology.rawValue), .updated(methods.rawValue), .inserted(sentinel.rawValue)])
    }

    @Test(arguments: RepositoryBackend.allCases)
    func replacingAPapersShelvesAnnouncesOnlyTheShelvesThatChanged(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let kept = try await repos.shelves.insert(name: "Kept")
        let left = try await repos.shelves.insert(name: "Left")
        let joined = try await repos.shelves.insert(name: "Joined")
        let paper = try await repos.papers.insert(.sample(shelves: [kept, left]))
        var changes = repos.shelves.changes.makeAsyncIterator()

        try await repos.papers.update(paper, .shelves([kept, joined]))
        try await repos.papers.update(paper, .shelves([kept, joined]))
        try await repos.papers.update(paper, .lastOpened(.now))
        let sentinel = try await repos.shelves.insert(name: "Sentinel")
        let announced = await [changes.next(), changes.next()]

        #expect(announced.contains(.updated(left.rawValue)))
        #expect(announced.contains(.updated(joined.rawValue)))
        #expect(await changes.next() == .inserted(sentinel.rawValue))
    }

    @Test(arguments: RepositoryBackend.allCases)
    func detailsAndMetadataChangesAreAnnouncedOnEveryShelfThePaperIsOn(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let ecology = try await repos.shelves.insert(name: "Ecology")
        let methods = try await repos.shelves.insert(name: "Methods")
        _ = try await repos.shelves.insert(name: "Untouched")
        let paper = try await repos.papers.insert(.sample(shelves: [ecology, methods]))
        let unshelved = try await repos.papers.insert(.sample("Unshelved"))
        var changes = repos.shelves.changes.makeAsyncIterator()
        let found = PaperMetadata(title: "Kelp", authors: ["Scott Ling"], journal: "Nature", year: 2024, source: .crossref)
        let details = PaperDetailsChange(title: "Kelp forests", authors: ["Scott Ling"], journal: "Nature", year: 2024, doi: nil)

        try await repos.papers.update(unshelved, .metadata(found))
        try await repos.papers.update(paper, .metadata(found))
        let afterMetadata = await [changes.next(), changes.next()]
        try await repos.papers.update(paper, .details(details))
        let afterDetails = await [changes.next(), changes.next()]
        let sentinel = try await repos.shelves.insert(name: "Sentinel")

        for announced in [afterMetadata, afterDetails] {
            #expect(announced.contains(.updated(ecology.rawValue)))
            #expect(announced.contains(.updated(methods.rawValue)))
        }
        #expect(await changes.next() == .inserted(sentinel.rawValue))
    }

    @Test(arguments: RepositoryBackend.allCases)
    func deletingAPaperIsAnnouncedOnEveryShelfItWasOn(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let ecology = try await repos.shelves.insert(name: "Ecology")
        let methods = try await repos.shelves.insert(name: "Methods")
        _ = try await repos.shelves.insert(name: "Untouched")
        let paper = try await repos.papers.insert(.sample(shelves: [ecology, methods]))
        let unshelved = try await repos.papers.insert(.sample("Unshelved"))
        var changes = repos.shelves.changes.makeAsyncIterator()

        try await repos.papers.delete(unshelved)
        try await repos.papers.delete(paper)
        let sentinel = try await repos.shelves.insert(name: "Sentinel")
        let announced = await [changes.next(), changes.next()]

        #expect(announced.contains(.updated(ecology.rawValue)))
        #expect(announced.contains(.updated(methods.rawValue)))
        #expect(await changes.next() == .inserted(sentinel.rawValue))
    }

    @Test(arguments: RepositoryBackend.allCases)
    func addingAndRemovingAPaperIsAnnouncedOnTheShelfStream(backend: RepositoryBackend) async throws {
        let repos = try backend.make()
        let shelf = try await repos.shelves.insert(name: "Ecology")
        let paper = try await repos.papers.insert(.sample())
        var changes = repos.shelves.changes.makeAsyncIterator()

        try await repos.shelves.add(paper: paper, to: shelf)
        try await repos.shelves.add(paper: paper, to: shelf)
        try await repos.shelves.remove(paper: paper, from: shelf)
        let sentinel = try await repos.shelves.insert(name: "Sentinel")

        #expect(await [changes.next(), changes.next(), changes.next()]
            == [.updated(shelf.rawValue), .updated(shelf.rawValue), .inserted(sentinel.rawValue)])
    }
}
