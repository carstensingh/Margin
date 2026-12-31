// Tests for Paper info and paper formatting: rows, badge, DOI copy, shelves, display strings.
import Foundation
import Testing
@testable import Margin

@MainActor
struct PaperInfoViewModelTests {
    @Test func loadsThePaperItsShelvesAndFileFacts() async throws {
        let environment = try LibraryTestEnvironment()
        let shelf = try await environment.repositories.shelves.insert(name: "Marine ecology")
        _ = try await environment.repositories.shelves.insert(name: "Statistics")
        let paper = try await environment.importSample(named: "ling-kelp-2024.pdf")
        try await environment.repositories.papers.update(paper.id, .shelves([shelf]))
        let model = environment.coordinator.makePaperInfoModel(for: paper.id)

        await model.reload()

        #expect(model.paper?.title == "ling-kelp-2024")
        #expect(model.paper?.metadataSource.badgeTitle == "From file name")
        #expect(model.showsFileName)
        #expect(model.fileName == "ling-kelp-2024.pdf")
        #expect(model.shelves.map(\.name) == ["Marine ecology"])
        #expect(model.fileLine?.hasPrefix("PDF · ") == true)
        #expect(model.fileLine?.hasSuffix(" · 1 page") == true)
        #expect(model.authorsValue == nil)
        #expect(model.yearValue == nil)
        #expect(model.highlightsTitle == "Highlights")
        #expect(model.fileURL == environment.fileStore.url(for: paper.fileName))
    }

    @Test func savingAFieldMarksThePaperEdited() async throws {
        let environment = try LibraryTestEnvironment()
        let paper = try await environment.importSample(title: "Kelp collapse")
        let model = environment.coordinator.makePaperInfoModel(for: paper.id)
        await model.reload()

        model.edit(.authors)
        let editor = try #require(model.editor)
        #expect(editor.field.title == "Authors")
        #expect(!editor.canSave)
        editor.text = "Scott D. Ling\n\nCraig R. Johnson \nKen Ridgway"
        #expect(editor.canSave)
        await model.save(editor)

        #expect(model.editor == nil)
        #expect(model.paper?.authors == ["Scott D. Ling", "Craig R. Johnson", "Ken Ridgway"])
        #expect(model.authorsValue == "Ling, Johnson, Ridgway")
        #expect(model.paper?.metadataSource == .edited)
        #expect(model.paper?.title == "Kelp collapse")
        #expect(!model.showsFileName)
    }

    @Test func yearMustBeANumberAndDOIAndJournalAreTrimmed() async throws {
        let environment = try LibraryTestEnvironment()
        let paper = try await environment.importSample()
        let model = environment.coordinator.makePaperInfoModel(for: paper.id)
        await model.reload()

        model.edit(.year)
        let year = try #require(model.editor)
        year.text = "20x4"
        #expect(!year.canSave)
        year.text = "2024"
        await model.save(year)
        model.edit(.journal)
        let journal = try #require(model.editor)
        journal.text = " Nature "
        await model.save(journal)
        model.edit(.doi)
        let doi = try #require(model.editor)
        doi.text = "10.1038/s41586-024-07123-4"
        await model.save(doi)

        #expect(model.yearValue == "2024")
        #expect(model.paper?.journal == "Nature")
        #expect(model.paper?.doi == "10.1038/s41586-024-07123-4")
    }

    @Test func anInvalidDOIIsNotSavedAndThePreviousValueStays() async throws {
        let environment = try LibraryTestEnvironment()
        let paper = try await environment.importSample()
        let model = environment.coordinator.makePaperInfoModel(for: paper.id)
        await model.reload()
        model.edit(.doi)
        let valid = try #require(model.editor)
        valid.text = "doi:10.1038/s41586-024-07123-4"
        await model.save(valid)

        for text in ["abc", "10.12/short", "https://doi.org/abc"] {
            model.edit(.doi)
            let invalid = try #require(model.editor)
            invalid.text = text
            await model.save(invalid)
            #expect(model.editor == nil)
            #expect(model.paper?.doi == "10.1038/s41586-024-07123-4")
        }
        let stored = try await environment.paper(paper.id)
        #expect(stored.doi == "10.1038/s41586-024-07123-4")
    }

    @Test func copyingTheDOIShowsCopiedForAMoment() async throws {
        let environment = try LibraryTestEnvironment()
        let paper = try await environment.addPaper("Kelp collapse")
        var copied: [String] = []
        let model = PaperInfoViewModel(
            paperID: paper.id,
            services: environment.services,
            coordinator: environment.coordinator,
            copiedDuration: .milliseconds(50)
        ) { copied.append($0) }
        await model.reload()

        let reset = model.copyDOI()
        #expect(model.isDOICopied)
        await reset?.value

        #expect(!model.isDOICopied)
        #expect(copied == ["10.1000/example"])
    }

    @Test func actionsRouteThroughTheCoordinator() async throws {
        let environment = try LibraryTestEnvironment()
        let paper = try await environment.addPaper("Kelp collapse")
        _ = try await environment.repositories.highlights.insert(.sample(on: paper.id))
        let model = environment.coordinator.makePaperInfoModel(for: paper.id)
        await model.reload()

        model.open()
        model.showHighlights()
        model.editShelves()
        model.remove()

        #expect(model.highlightsTitle == "Highlights · 1")
        #expect(environment.router.readers == [paper.id])
        #expect(environment.router.highlights == [paper.id])
        #expect(environment.coordinator.shelfPicker?.paperID == paper.id)
        #expect(environment.coordinator.removal?.popsOnConfirm == true)
        #expect(environment.coordinator.removal?.title == "Remove this paper and its 1 highlight?")
    }

    @Test func shelfPickerSavesTheChosenShelves() async throws {
        let environment = try LibraryTestEnvironment()
        let marine = try await environment.repositories.shelves.insert(name: "Marine ecology")
        let statistics = try await environment.repositories.shelves.insert(name: "Statistics")
        let paper = try await environment.addPaper("Kelp collapse", shelves: [marine])
        environment.coordinator.editShelves(of: paper)
        let picker = try #require(environment.coordinator.shelfPicker)
        await picker.selection.load()
        let shelves = picker.selection.shelves

        #expect(picker.selection.isSelected(shelves[0]))
        picker.selection.toggle(shelves[0])
        picker.selection.toggle(shelves[1])
        await picker.save()

        #expect(try await environment.paper(paper.id).shelfIDs == [statistics])
    }

    @Test func formattingMatchesTheFrames() {
        let authors = ["Scott D. Ling", "Craig R. Johnson", "Ken Ridgway"]
        var paper = PaperSnapshot(
            id: PaperID(), title: "Kelp", authors: authors, year: 2024, journal: "Nature", doi: nil,
            metadataSource: .crossref, fileName: "x/ling-kelp-2024.pdf", fileType: .pdf, license: nil,
            dateAdded: .now, lastOpened: nil, preferredReadingMode: .reflowed, shelfIDs: [],
            highlightCount: 0, hasBookmark: false
        )

        #expect(PaperFormatting.cardLine(paper) == "Ling et al. · 2024")
        #expect(PaperFormatting.listLine(paper) == "Ling et al. · 2024 · Nature")
        paper.authors = ["Thomas Wernberg", "Smale, Dan"]
        paper.journal = nil
        #expect(PaperFormatting.listLine(paper) == "Wernberg and Smale · 2024")
        paper.authors = []
        paper.year = nil
        #expect(PaperFormatting.cardLine(paper).isEmpty)
        #expect(PaperFormatting.familyNames(authors) == "Ling, Johnson, Ridgway")
        #expect(PaperFormatting.paperCount(1) == "1 paper")
        #expect(PaperFormatting.paperCount(6) == "6 papers")
        #expect(PaperFormatting.shelfCount(3) == "3 shelves")
        #expect(PaperFormatting.fileSize(2_100_000) == "2.1 MB")
        #expect(PaperFormatting.fileSize(48_200) == "48 KB")
        #expect(PaperFormatting.displayFileName(paper.fileName) == "ling-kelp-2024.pdf")
        #expect(PaperFormatting.highlightsButton(7) == "Highlights · 7")
        let facts = PDFFileFacts(fileName: "a.pdf", byteCount: 2_100_000, pageCount: 14, isScanned: false, title: nil, authors: [])
        #expect(PaperFormatting.fileLine(facts) == "PDF · 2.1 MB · 14 pages")
        #expect(PaperFormatting.sourceLine(origin: "Shared", facts: facts) == "Shared · 2.1 MB · 14 pages")
        let added = DateComponents(calendar: .current, year: 2026, month: 12, day: 12, hour: 12).date
        #expect(added.map { PaperFormatting.added($0, locale: Locale(identifier: "en_GB")) } == "12 Dec 2026")
        #expect(added.map { PaperFormatting.added($0, locale: Locale(identifier: "en_US")) } == "Dec 12, 2026")
        #expect(MetadataSource.crossref.badgeTitle == "Crossref")
        #expect(MetadataSource.pdfAttributes.badgeTitle == "From PDF")
        #expect(MetadataSource.edited.badgeTitle == "Edited")
    }
}
