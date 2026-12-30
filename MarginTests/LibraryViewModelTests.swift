// Tests for the Library view model and coordinator: grouping, Continue reading, routes, removal.
import Foundation
import Testing
@testable import Margin

@MainActor
struct LibraryViewModelTests {
    @Test func emptyLibraryHasNoPapersAndNoUnshelvedRow() async throws {
        let environment = try LibraryTestEnvironment()
        _ = try await environment.repositories.shelves.insert(name: "Marine ecology")
        let model = environment.coordinator.makeLibraryModel()

        #expect(!model.isLoaded)
        await model.reload()

        #expect(model.isLoaded)
        #expect(!model.hasPapers)
        #expect(model.continueReading == nil)
        #expect(model.sections.map(\.title) == ["Marine ecology"])
        #expect(model.sections.first?.papers.isEmpty == true)
    }

    @Test func papersAreGroupedByShelfWithUnshelvedLast() async throws {
        let environment = try LibraryTestEnvironment()
        let marine = try await environment.repositories.shelves.insert(name: "Marine ecology")
        let statistics = try await environment.repositories.shelves.insert(name: "Statistics")
        let both = try await environment.addPaper("Kelp collapse", shelves: [marine, statistics])
        let single = try await environment.addPaper("Thermal tolerance", shelves: [marine])
        let loose = try await environment.addPaper("Loose paper")
        let model = environment.coordinator.makeLibraryModel()

        await model.reload()

        #expect(model.hasPapers)
        #expect(model.sections.map(\.title) == ["Marine ecology", "Statistics", "Unshelved"])
        #expect(model.sections.map(\.scope) == [.shelf(marine), .shelf(statistics), .unshelved])
        #expect(Set(model.sections[0].papers.map(\.id)) == [both.id, single.id])
        #expect(model.sections[1].papers.map(\.id) == [both.id])
        #expect(model.sections[2].papers.map(\.id) == [loose.id])
    }

    @Test func continueReadingIsTheMostRecentlyOpenedPaper() async throws {
        let environment = try LibraryTestEnvironment()
        let older = try await environment.addPaper("Older")
        let newer = try await environment.addPaper("Newer")
        _ = try await environment.addPaper("Unread")
        try await environment.repositories.papers.update(older.id, .lastOpened(Date(timeIntervalSince1970: 100)))
        try await environment.repositories.papers.update(newer.id, .lastOpened(Date(timeIntervalSince1970: 200)))
        let model = environment.coordinator.makeLibraryModel()

        await model.reload()

        #expect(model.continueReading?.id == newer.id)
    }

    @Test func actionsRouteThroughTheCoordinator() async throws {
        let environment = try LibraryTestEnvironment()
        let paper = try await environment.addPaper("Kelp collapse")
        let model = environment.coordinator.makeLibraryModel()
        await model.reload()
        let section = try #require(model.sections.first)

        model.open(paper)
        model.openShelf(section)
        model.showSettings()
        model.showInfo(paper)
        model.startImport()
        model.move(paper)
        model.remove(paper)
        environment.coordinator.showHighlights(paper.id)

        #expect(environment.router.readers == [paper.id])
        #expect(environment.router.highlights == [paper.id])
        #expect(environment.router.routes == [.shelf(.unshelved), .settings, .paperInfo(paper.id)])
        #expect(environment.coordinator.isImporterPresented)
        #expect(environment.coordinator.shelfPicker?.paperID == paper.id)
        #expect(environment.coordinator.removal == PaperRemoval(paper: paper, popsOnConfirm: false))
    }

    @Test func observingReloadsWhenThePapersChange() async throws {
        let environment = try LibraryTestEnvironment()
        let model = environment.coordinator.makeLibraryModel()
        let observation = Task { await model.observe() }
        defer { observation.cancel() }
        while !model.isLoaded {
            try await Task.sleep(for: .milliseconds(10))
        }

        _ = try await environment.addPaper("Kelp collapse")
        for _ in 0..<200 where !model.hasPapers {
            try await Task.sleep(for: .milliseconds(10))
        }

        #expect(model.hasPapers)
    }

    @Test func confirmedRemovalDeletesThePaperItsFileAndItsTextCache() async throws {
        let environment = try LibraryTestEnvironment()
        let paper = try await environment.importSample()
        let page = PageText(pageIndex: 0, blocks: [], source: .pdfKit)
        try environment.textCache.save(page, for: TextCacheKey(paperID: paper.id, contentHash: "a", extractorVersion: 1, pageIndex: 0))

        environment.coordinator.askToRemove(paper, popsOnConfirm: true)
        #expect(environment.coordinator.removal?.title == "Remove this paper?")
        await environment.coordinator.confirmRemoval()

        #expect(environment.coordinator.removal == nil)
        #expect(try await environment.repositories.papers.paper(paper.id) == nil)
        #expect(environment.fileStore.storedEntries.isEmpty)
        #expect(try environment.textCache.contentHashes(for: paper.id).isEmpty)
        #expect(environment.router.popCount == 1)
    }

    @Test func removalTitleCountsTheHighlights() async throws {
        let environment = try LibraryTestEnvironment()
        let paper = try await environment.addPaper("Kelp collapse")
        _ = try await environment.repositories.highlights.insert(.sample(on: paper.id))
        _ = try await environment.repositories.highlights.insert(.sample(on: paper.id, page: 1))

        environment.coordinator.askToRemove(try await environment.paper(paper.id))

        #expect(environment.coordinator.removal?.title == "Remove this paper and its 2 highlights?")
        #expect(environment.router.popCount == 0)
    }

    @Test func deletingAShelfLeavesItsPapersUnshelved() async throws {
        let environment = try LibraryTestEnvironment()
        let shelfID = try await environment.repositories.shelves.insert(name: "Marine ecology")
        let paper = try await environment.addPaper("Kelp collapse", shelves: [shelfID])
        let shelf = try #require(try await environment.repositories.shelves.all().first)
        environment.services.settings.importShelf = .shelf(shelfID)
        environment.services.shelfPreferences.save(ShelfViewChoice(unreadOnly: true), for: .shelf(shelfID))

        environment.coordinator.askToDelete(shelf, popsOnConfirm: true)
        await environment.coordinator.confirmShelfDeletion()
        let model = environment.coordinator.makeLibraryModel()
        await model.reload()

        #expect(environment.coordinator.shelfDeletion == nil)
        #expect(model.sections.map(\.title) == ["Unshelved"])
        #expect(model.sections.first?.papers.map(\.id) == [paper.id])
        #expect(environment.services.settings.importShelf == .askEachTime)
        #expect(environment.services.shelfPreferences.choice(for: .shelf(shelfID)) == ShelfViewChoice())
        #expect(environment.router.popCount == 1)
    }
}
