// Tests for the Outline sheet view model: entries, the current section and the jump anchor.
import Foundation
import Testing
@testable import Margin

@MainActor
struct OutlineSheetViewModelTests {
    private let pages: [Int: [(String, BlockKind)]] = [
        0: [("Kelp forest collapse", .heading), ("1. Introduction", .heading), ("Kelp forests are declining.", .paragraph)],
        1: [("Urchins graze the reef.", .paragraph), ("2. Methods", .heading), ("2.1 Study sites", .heading), ("Sites lie on the east coast.", .paragraph)],
        2: [("Divers counted urchins.", .paragraph)]
    ]

    private func makeModel(at anchor: TextAnchor?, onSelect: @escaping (TextAnchor) -> Void = { _ in }) throws -> OutlineSheetViewModel {
        let extractor = ScriptedPagesExtractor(pages: pages)
        let url = try SamplePDF.write(pages: 3)
        return OutlineSheetViewModel(
            paper: PaperHandle(id: PaperID(), fileURL: url, pageCount: 3),
            currentAnchor: anchor,
            provider: OutlineChain.make(extractor: extractor),
            extractor: extractor,
            onSelect: onSelect
        )
    }

    private func anchor(_ quoted: String, page: Int) -> TextAnchor {
        TextAnchor(quoted: quoted, before: "", after: "", pageIndex: page)
    }

    @Test func loadsTheEntriesWithPageNumbers() async throws {
        let model = try makeModel(at: nil)

        await model.load()

        #expect(model.isLoaded)
        #expect(model.entries.map(\.title) == ["1. Introduction", "2. Methods", "2.1 Study sites"])
        #expect(model.entries.map(model.pageLabel) == ["1", "2", "2"])
        #expect(model.currentID == nil)
        #expect(model.isLast(model.entries[2]))
        #expect(!model.isLast(model.entries[0]))
    }

    @Test func theCurrentSectionHoldsTheTopOfTheVisibleText() async throws {
        let inIntroduction = try makeModel(at: anchor("Kelp forests are declining.", page: 0))
        await inIntroduction.load()
        #expect(inIntroduction.entries.first(where: inIntroduction.isCurrent)?.title == "1. Introduction")

        let beforeMethods = try makeModel(at: anchor("Urchins graze the reef.", page: 1))
        await beforeMethods.load()
        #expect(beforeMethods.entries.first(where: beforeMethods.isCurrent)?.title == "1. Introduction")

        let inSubsection = try makeModel(at: anchor("Sites lie on the east coast.", page: 1))
        await inSubsection.load()
        #expect(inSubsection.entries.first(where: inSubsection.isCurrent)?.title == "2.1 Study sites")

        let laterPage = try makeModel(at: anchor("Divers counted urchins.", page: 2))
        await laterPage.load()
        #expect(laterPage.entries.first(where: laterPage.isCurrent)?.title == "2.1 Study sites")
    }

    @Test func selectingAnEntryPassesItsAnchor() async throws {
        var selected: [TextAnchor] = []
        let model = try makeModel(at: nil) { selected.append($0) }
        await model.load()

        model.select(model.entries[1])
        model.select(OutlineEntry(id: 9, title: "References", level: 0, pageIndex: 2, anchor: nil))

        #expect(selected == [anchor("2. Methods", page: 1), anchor("", page: 2)])
    }

    @Test func theCoordinatorReportsAnEmptyOutlineForAPaperWithoutHeadings() async throws {
        let extractor = ScriptedPagesExtractor(pages: [0: [("Only body text", .paragraph)]])
        let url = try SamplePDF.write(pages: 1)
        let coordinator = OutlineCoordinator(extractor: extractor)
        let paper = PaperHandle(id: PaperID(), fileURL: url, pageCount: 1)

        let entries = await coordinator.entries(for: paper)
        _ = coordinator.makeSheet(paper: paper, currentAnchor: nil) { _ in }

        #expect(entries.isEmpty)
    }
}
