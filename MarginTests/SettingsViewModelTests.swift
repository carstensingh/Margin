// Tests for app settings and the Settings view model.
import Foundation
import Testing
@testable import Margin

@MainActor
struct SettingsViewModelTests {
    private func pick(_ title: String, _ kind: SettingsChoiceKind, in model: SettingsViewModel) throws {
        let option = try #require(model.options(for: kind).first { $0.title == title })
        model.select(option, for: kind)
    }

    @Test func defaultsAreTheFirstChoiceOfEveryRow() async throws {
        let environment = try LibraryTestEnvironment()
        let model = SettingsViewModel(services: environment.services, coordinator: environment.coordinator, version: "1.0 (14)")
        await model.reload()

        #expect(model.value(for: .appearance) == "System")
        #expect(model.value(for: .readingFont) == "Charter")
        #expect(model.value(for: .textSize) == "Follows Dynamic Type")
        #expect(model.value(for: .defaultView) == "Reflowed")
        #expect(model.value(for: .openPapersAt) == "Bookmark")
        #expect(model.value(for: .scannedPDFs) == "Recognize text on import")
        #expect(model.value(for: .importShelf) == "Ask each time")
        #expect(model.manageShelvesValue == "0 shelves")
        #expect(model.version == "1.0 (14)")
    }

    @Test func optionsFollowTheDesignTables() async throws {
        let environment = try LibraryTestEnvironment()
        _ = try await environment.repositories.shelves.insert(name: "Marine ecology")
        _ = try await environment.repositories.shelves.insert(name: "Statistics")
        let model = environment.coordinator.makeSettingsModel()
        await model.reload()

        #expect(model.options(for: .appearance).map(\.title) == ["System", "Light", "Dark"])
        #expect(model.options(for: .readingFont).map(\.title) == ["Charter", "New York", "Georgia", "Iowan Old Style"])
        #expect(model.options(for: .textSize).map(\.title) == ["Follows Dynamic Type", "16 pt", "18 pt", "20 pt", "22 pt"])
        #expect(model.options(for: .defaultView).map(\.title) == ["Reflowed", "Column"])
        #expect(model.options(for: .openPapersAt).map(\.title) == ["Last position", "Bookmark"])
        #expect(model.options(for: .scannedPDFs).map(\.title) == ["Recognize text on import", "Ask each time", "Never"])
        #expect(model.options(for: .importShelf).map(\.title) == ["Ask each time", "Unshelved", "Marine ecology", "Statistics"])
        #expect(model.manageShelvesValue == "2 shelves")
        #expect(SettingsChoiceKind.importShelf.title == "Shelf for new imports")
    }

    @Test func choicesApplyAtOnceAndPersist() async throws {
        let environment = try LibraryTestEnvironment()
        let shelf = try await environment.repositories.shelves.insert(name: "Marine ecology")
        let model = environment.coordinator.makeSettingsModel()
        await model.reload()

        try pick("Dark", .appearance, in: model)
        try pick("Georgia", .readingFont, in: model)
        try pick("20 pt", .textSize, in: model)
        try pick("Column", .defaultView, in: model)
        try pick("Last position", .openPapersAt, in: model)
        try pick("Never", .scannedPDFs, in: model)
        try pick("Marine ecology", .importShelf, in: model)

        let stored = AppSettings(suiteName: environment.services.settings.suiteName)
        #expect(stored.appearance == .dark)
        #expect(environment.coordinator.appearance == .dark)
        #expect(stored.readingFont == .georgia)
        #expect(stored.textSize == .points20)
        #expect(stored.textSize.points == 20)
        #expect(stored.defaultView == .column)
        #expect(stored.openPapersAt == .lastPosition)
        #expect(stored.scannedPDFs == .never)
        #expect(stored.importShelf == .shelf(shelf))
        #expect(model.value(for: .importShelf) == "Marine ecology")
        #expect(model.options(for: .appearance).filter(\.isSelected).map(\.title) == ["Dark"])

        try pick("Bookmark", .openPapersAt, in: model)
        #expect(stored.openPapersAt == .bookmark)
        try pick("Unshelved", .importShelf, in: model)
        #expect(stored.importShelf == .unshelved)
    }

    @Test func aDeletedImportShelfReadsAsAskEachTime() async throws {
        let environment = try LibraryTestEnvironment()
        environment.services.settings.importShelf = .shelf(ShelfID())
        let model = environment.coordinator.makeSettingsModel()
        await model.reload()

        #expect(model.value(for: .importShelf) == "Ask each time")
    }

    @Test func rowsRouteThroughTheCoordinator() throws {
        let environment = try LibraryTestEnvironment()
        let model = environment.coordinator.makeSettingsModel()

        model.showChoice(.textSize)
        model.showManageShelves()
        model.showPrivacy()

        #expect(environment.router.routes == [.settingsChoice(.textSize), .manageShelves(reordering: false), .privacy])
    }

    @Test func manageShelvesAddsRenamesReordersAndAsksBeforeDeleting() async throws {
        let environment = try LibraryTestEnvironment()
        let model = environment.coordinator.makeManageShelvesModel(reordering: false)

        model.beginNewShelf()
        #expect(!model.canAdd)
        model.nameText = "Marine ecology"
        await model.addShelf()
        model.beginNewShelf()
        model.nameText = "Statistics"
        await model.addShelf()
        model.beginNewShelf()
        model.nameText = "Methods"
        await model.addShelf()
        await model.reload()
        #expect(model.shelves.map(\.name) == ["Marine ecology", "Statistics", "Methods"])

        model.toggleReordering()
        #expect(model.isReordering)
        await model.move(from: IndexSet(integer: 2), to: 0)
        model.beginRename(model.shelves[1])
        #expect(!model.canRename)
        model.nameText = "Kelp"
        await model.rename()
        await model.reload()
        #expect(model.shelves.map(\.name) == ["Methods", "Kelp", "Statistics"])

        model.delete(model.shelves[2])
        #expect(environment.coordinator.shelfDeletion == ShelfDeletion(shelf: model.shelves[2], popsOnConfirm: false))
        await environment.coordinator.confirmShelfDeletion()
        await model.reload()
        #expect(model.shelves.map(\.name) == ["Methods", "Kelp"])
        #expect(environment.router.popCount == 0)
    }
}
