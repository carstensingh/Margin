// Tests for the Import sheet view model: facts, edited details, shelf choice, cancel.
import Foundation
import Testing
@testable import Margin

@MainActor
struct ImportSheetViewModelTests {
    private func sheet(_ environment: LibraryTestEnvironment, _ url: URL, origin: ImportOrigin = .files) throws -> ImportSheetViewModel {
        let facts = try environment.services.inspector.facts(at: url)
        return ImportSheetViewModel(url: url, origin: origin, facts: facts, services: environment.services)
    }

    @Test func fieldsStartFromWhatThePDFProvides() throws {
        let environment = try LibraryTestEnvironment()
        let titled = try SamplePDF.write(named: "a.pdf", title: "Kelp collapse", author: "Scott Ling; Ken Ridgway", pages: 2)
        let untitled = try SamplePDF.write(named: "ling-kelp-2024.pdf", text: nil)

        let first = try sheet(environment, titled, origin: .shared)
        let second = try sheet(environment, untitled)

        #expect(first.title == "Kelp collapse")
        #expect(first.authors == "Scott Ling, Ken Ridgway")
        #expect(first.sourceLine.hasPrefix("Shared · "))
        #expect(first.sourceLine.hasSuffix(" · 2 pages"))
        #expect(!first.hasEdits)
        #expect(second.title == "ling-kelp-2024")
        #expect(second.sourceLine.hasPrefix("Files · "))
        #expect(second.sourceLine.hasSuffix(" · 1 page · scanned"))
    }

    @Test func addWithoutEditsKeepsThePDFSource() async throws {
        let environment = try LibraryTestEnvironment()
        let model = try sheet(environment, try SamplePDF.write(title: "Kelp collapse"))

        let id = try await model.add()

        let paper = try await environment.paper(id)
        #expect(paper.metadataSource == .pdfAttributes)
        #expect(paper.shelfIDs.isEmpty)
    }

    @Test func addWithEditsSavesThemAsEdited() async throws {
        let environment = try LibraryTestEnvironment()
        let model = try sheet(environment, try SamplePDF.write())
        model.title = "Thermal tolerance of Ecklonia radiata"
        model.authors = "Thomas Wernberg, Dan Smale"
        model.year = "2023"
        model.doi = " 10.1111/gcb.1 "

        let id = try await model.add()

        let paper = try await environment.paper(id)
        #expect(paper.title == "Thermal tolerance of Ecklonia radiata")
        #expect(paper.authors == ["Thomas Wernberg", "Dan Smale"])
        #expect(paper.year == 2023)
        #expect(paper.doi == "10.1111/gcb.1")
        #expect(paper.metadataSource == .edited)
    }

    @Test func anEditInTheSheetKeepsTheFoundDOIAndTheLookedUpDetails() async throws {
        let environment = try LibraryTestEnvironment()
        await environment.lookup.script(.success(.kelp))
        let url = try SamplePDF.write(title: "Kelp draft", text: "Kelp https://doi.org/10.1002/ece3.7201")
        let model = try sheet(environment, url)
        model.year = "2019"

        let id = try await model.add()

        let paper = try await environment.paper(id) { $0.journal != nil }
        #expect(paper.doi == "10.1002/ece3.7201")
        #expect(paper.year == 2019)
        #expect(paper.title == "Kelp forest collapse and urchin barrens")
        #expect(paper.authors == ["Scott D. Ling", "Craig R. Johnson"])
        #expect(paper.journal == "Nature")
        #expect(paper.metadataSource == .edited)
    }

    @Test func aDOITypedInTheSheetIsNormalizedAndOtherFieldsStay() async throws {
        let environment = try LibraryTestEnvironment()
        let model = try sheet(environment, try SamplePDF.write(title: "Kelp collapse"))
        model.doi = "https://doi.org/10.1111/gcb.1."

        let id = try await model.add()

        let paper = try await environment.paper(id)
        #expect(paper.doi == "10.1111/gcb.1")
        #expect(paper.title == "Kelp collapse")
        #expect(paper.metadataSource == .pdfAttributes)
    }

    @Test func anInvalidDOITypedInTheSheetIsNotSaved() async throws {
        let environment = try LibraryTestEnvironment()
        let model = try sheet(environment, try SamplePDF.write(title: "Kelp collapse"))
        model.doi = "abc"

        let id = try await model.add()

        let paper = try await environment.paper(id)
        #expect(paper.doi == nil)
        #expect(paper.title == "Kelp collapse")
    }

    @Test func addPlacesThePaperOnTheChosenAndNewShelves() async throws {
        let environment = try LibraryTestEnvironment()
        let marine = try await environment.repositories.shelves.insert(name: "Marine ecology")
        _ = try await environment.repositories.shelves.insert(name: "Statistics")
        let model = try sheet(environment, try SamplePDF.write())
        await model.shelves.load()
        let first = try #require(model.shelves.shelves.first)

        model.shelves.toggle(first)
        model.shelves.beginNewShelf()
        #expect(!model.shelves.canAddShelf)
        model.shelves.newShelfName = " Methods "
        await model.shelves.addShelf()
        let id = try await model.add()

        let paper = try await environment.paper(id)
        let names = try await environment.repositories.shelves.all().map(\.name)
        #expect(names == ["Marine ecology", "Statistics", "Methods"])
        #expect(paper.shelfIDs.count == 2)
        #expect(paper.shelfIDs.contains(marine))
    }

    @Test func coordinatorAsksWithTheSheetAndQueuesTheNextFile() async throws {
        let environment = try LibraryTestEnvironment()
        let coordinator = environment.coordinator
        let first = try SamplePDF.write(named: "first.pdf")
        let second = try SamplePDF.write(named: "second.pdf", text: "Coral reefs")

        await coordinator.importFiles([first, second], origin: .files)
        let firstSheet = try #require(coordinator.importSheet)
        #expect(firstSheet.url == first)
        await coordinator.completeImport(firstSheet)

        let secondSheet = try #require(coordinator.importSheet)
        #expect(secondSheet.url == second)
        await coordinator.cancelImport()

        #expect(coordinator.importSheet == nil)
        #expect(coordinator.message == nil)
        #expect(try await environment.repositories.papers.all(sortedBy: .dateAdded).count == 1)
    }

    @Test func cancelDiscardsASharedCopy() async throws {
        let environment = try LibraryTestEnvironment()
        let shared = try SamplePDF.write(named: "shared.pdf", in: environment.inbox.directory)

        #expect(environment.coordinator.origin(of: shared) == .shared)
        await environment.coordinator.importFiles([shared], origin: .shared)
        #expect(environment.coordinator.importSheet?.origin == .shared)
        await environment.coordinator.cancelImport()

        #expect(!FileManager.default.fileExists(atPath: shared.path))
    }

    @Test func presetShelfImportsWithoutTheSheet() async throws {
        let environment = try LibraryTestEnvironment()
        let shelf = try await environment.repositories.shelves.insert(name: "Marine ecology")
        environment.services.settings.importShelf = .shelf(shelf)
        await environment.coordinator.importFiles([try SamplePDF.write(named: "a.pdf")], origin: .files)
        environment.services.settings.importShelf = .unshelved
        await environment.coordinator.importFiles([try SamplePDF.write(named: "b.pdf", text: "Other")], origin: .files)
        environment.services.settings.importShelf = .shelf(ShelfID())
        await environment.coordinator.importFiles([try SamplePDF.write(named: "c.pdf", text: "Third")], origin: .files)

        let papers = try await environment.repositories.papers.all(sortedBy: .title)
        #expect(papers.map(\.title) == ["a", "b"])
        #expect(papers.map(\.shelfIDs) == [[shelf], []])
        #expect(environment.coordinator.importSheet?.url.lastPathComponent == "c.pdf")
    }

    @Test func failuresShowTheDrawnAlertTitles() async throws {
        let environment = try LibraryTestEnvironment()
        let coordinator = environment.coordinator

        await coordinator.importFiles([try SamplePDF.writeGarbage(named: "notes.txt")], origin: .files)
        #expect(coordinator.message == UserMessage(title: "Only PDF files can be imported", detail: nil))
        await coordinator.dismissMessage()

        await coordinator.importFiles([try SamplePDF.writeGarbage(named: "broken.pdf")], origin: .files)
        #expect(coordinator.message == UserMessage(title: "This file can't be opened", detail: nil))
        await coordinator.dismissMessage()

        let original = try SamplePDF.write(named: "kelp.pdf")
        _ = try await environment.services.importer.importFile(at: original, to: [])
        await coordinator.importFiles([original], origin: .files)
        await coordinator.completeImport(try #require(coordinator.importSheet))
        #expect(coordinator.message == UserMessage(title: "This paper is already in your library", detail: nil))
        #expect(coordinator.importSheet == nil)
        await coordinator.dismissMessage()
        #expect(coordinator.message == nil)
    }
}
