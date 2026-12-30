// Tests for Shelf detail: filters, sort and reversal, remembered choices, rename, delete.
import Foundation
import Testing
@testable import Margin

@MainActor
struct ShelfDetailViewModelTests {
    private struct Shelf {
        let environment: LibraryTestEnvironment
        let id: ShelfID
        let read: PaperSnapshot
        let highlighted: PaperSnapshot
        let plain: PaperSnapshot
    }

    private func makeShelf() async throws -> Shelf {
        let environment = try LibraryTestEnvironment()
        let id = try await environment.repositories.shelves.insert(name: "Marine ecology")
        let read = try await environment.addPaper("Beta", shelves: [id], year: 2019)
        let highlighted = try await environment.addPaper("Alpha", shelves: [id], year: 2024)
        let plain = try await environment.addPaper("Gamma", shelves: [id], year: nil)
        try await environment.repositories.papers.update(read.id, .lastOpened(.now))
        _ = try await environment.repositories.highlights.insert(.sample(on: highlighted.id))
        _ = try await environment.repositories.highlights.insert(.sample(on: read.id))
        return Shelf(environment: environment, id: id, read: read, highlighted: highlighted, plain: plain)
    }

    @Test func loadsTheShelfNewestFirst() async throws {
        let shelf = try await makeShelf()
        let model = shelf.environment.coordinator.makeShelfModel(for: .shelf(shelf.id))

        await model.reload()

        #expect(model.title == "Marine ecology")
        #expect(model.canManage)
        #expect(model.papers.map(\.title) == ["Gamma", "Alpha", "Beta"])
    }

    @Test func filtersCombine() async throws {
        let shelf = try await makeShelf()
        let model = shelf.environment.coordinator.makeShelfModel(for: .shelf(shelf.id))
        await model.reload()

        model.toggleUnread()
        #expect(Set(model.papers.map(\.title)) == ["Alpha", "Gamma"])
        model.toggleHighlighted()
        #expect(model.papers.map(\.title) == ["Alpha"])
        model.toggleUnread()
        #expect(Set(model.papers.map(\.title)) == ["Alpha", "Beta"])
        model.toggleHighlighted()
        #expect(model.papers.count == 3)
    }

    @Test func sortsByTitleAndYearAndReversesOnASecondPick() async throws {
        let shelf = try await makeShelf()
        let model = shelf.environment.coordinator.makeShelfModel(for: .shelf(shelf.id))
        await model.reload()

        model.pick(.title)
        #expect(model.papers.map(\.title) == ["Alpha", "Beta", "Gamma"])
        model.pick(.title)
        #expect(model.papers.map(\.title) == ["Gamma", "Beta", "Alpha"])
        model.pick(.year)
        #expect(model.papers.map(\.title) == ["Alpha", "Beta", "Gamma"])
        #expect(!model.choice.isReversed)
        model.pick(.dateAdded)
        model.pick(.dateAdded)
        #expect(model.papers.map(\.title) == ["Beta", "Alpha", "Gamma"])
    }

    @Test func choiceIsRememberedPerShelf() async throws {
        let shelf = try await makeShelf()
        let other = try await shelf.environment.repositories.shelves.insert(name: "Statistics")
        let model = shelf.environment.coordinator.makeShelfModel(for: .shelf(shelf.id))
        model.toggleHighlighted()
        model.pick(.year)
        model.pick(.year)

        let reopened = shelf.environment.coordinator.makeShelfModel(for: .shelf(shelf.id))
        let untouched = shelf.environment.coordinator.makeShelfModel(for: .shelf(other))

        #expect(reopened.choice == ShelfViewChoice(unreadOnly: false, highlightedOnly: true, sort: .year, isReversed: true))
        #expect(untouched.choice == ShelfViewChoice())
    }

    @Test func renameChangesTheShelfName() async throws {
        let shelf = try await makeShelf()
        let model = shelf.environment.coordinator.makeShelfModel(for: .shelf(shelf.id))
        await model.reload()

        model.beginRename()
        #expect(model.isRenaming)
        #expect(model.renameText == "Marine ecology")
        #expect(!model.canRename)
        model.renameText = "  Kelp  "
        #expect(model.canRename)
        await model.rename()
        await model.reload()

        #expect(model.title == "Kelp")
    }

    @Test func removeFromShelfKeepsThePaperInTheLibrary() async throws {
        let shelf = try await makeShelf()
        let model = shelf.environment.coordinator.makeShelfModel(for: .shelf(shelf.id))
        await model.reload()

        await model.removeFromShelf(shelf.plain)
        await model.reload()
        let unshelved = shelf.environment.coordinator.makeShelfModel(for: .unshelved)
        await unshelved.reload()

        #expect(!model.papers.contains { $0.id == shelf.plain.id })
        #expect(unshelved.title == "Unshelved")
        #expect(!unshelved.canManage)
        #expect(unshelved.papers.map(\.id) == [shelf.plain.id])
    }

    @Test func menuAndRowActionsRouteThroughTheCoordinator() async throws {
        let shelf = try await makeShelf()
        let coordinator = shelf.environment.coordinator
        let model = coordinator.makeShelfModel(for: .shelf(shelf.id))
        await model.reload()

        model.open(shelf.read)
        model.showInfo(shelf.read)
        model.reorderShelves()
        model.deleteShelf()
        model.move(shelf.plain)
        model.remove(shelf.plain)

        #expect(shelf.environment.router.readers == [shelf.read.id])
        #expect(shelf.environment.router.routes == [.paperInfo(shelf.read.id), .manageShelves(reordering: true)])
        #expect(coordinator.shelfDeletion?.shelf.id == shelf.id)
        #expect(coordinator.shelfDeletion?.popsOnConfirm == true)
        #expect(coordinator.shelfPicker?.paperID == shelf.plain.id)
        #expect(coordinator.removal?.paper.id == shelf.plain.id)
    }
}
