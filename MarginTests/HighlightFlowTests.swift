// Checks creating, noting, listing, filtering and removing highlights through the view models.
import CoreGraphics
import Foundation
import Synchronization
import Testing
@testable import Margin

private final class Clipboard: Sendable {
    private let stored = Mutex("")

    var text: String {
        stored.withLock { $0 }
    }

    func set(_ text: String) {
        stored.withLock { $0 = text }
    }
}

@MainActor
struct HighlightFlowTests {
    private let library = InMemoryLibrary()
    private let log = StubStrategyLog()
    private let suite = "highlight-tests-\(UUID().uuidString)"
    private let clipboard = Clipboard()

    private var colors: DefaultsHighlightColorMemory {
        DefaultsHighlightColorMemory(suiteName: suite)
    }

    private var repository: InMemoryHighlightRepository {
        InMemoryHighlightRepository(library: library)
    }

    private func makePaper() async throws -> PaperID {
        let draft = PaperDraft(
            title: "Kelp forest collapse",
            authors: [],
            year: nil,
            journal: nil,
            doi: nil,
            metadataSource: .fileName,
            fileName: "kelp.pdf",
            fileType: .pdf,
            license: nil,
            shelfIDs: []
        )
        return try await library.insertPaper(draft)
    }

    private func makeReader(_ paper: PaperID, start: TextAnchor? = nil) -> ReaderViewModel {
        let clipboard = clipboard
        return ReaderViewModel(
            paperID: paper,
            papers: InMemoryPaperRepository(library: library),
            bookmarks: InMemoryBookmarkRepository(library: library),
            files: StubPaperFiles(),
            pages: StubPageCounter(count: 9),
            factory: StubReadingStrategyFactory(log: log),
            sections: StubSectionFinder(name: nil),
            preferences: AppSettings(suiteName: suite),
            lastPositions: DefaultsLastPositionStore(suiteName: suite),
            appearance: ReadingAppearance(),
            highlights: repository,
            highlightSections: StubHighlightSectionFinder(name: "3. Results"),
            colors: colors,
            startAnchor: start,
            copy: { clipboard.set($0) },
            close: {}
        )
    }

    private func anchor(_ quote: String, page: Int) -> TextAnchor {
        TextAnchor(quoted: quote, before: "before ", after: " after", pageIndex: page)
    }

    private func select(_ quote: String, page: Int, in reader: ReaderViewModel) {
        reader.highlighting.select(ReadingSelection(source: "item", anchor: anchor(quote, page: page), frame: CGRect(x: 40, y: 300, width: 200, height: 28)))
    }

    @Test func pickingAColorSavesTheHighlightWithItsSectionAndClearsTheSelection() async throws {
        let paper = try await makePaper()
        let reader = makeReader(paper)
        await reader.open()
        select("Kelp canopy loss", page: 3, in: reader)
        #expect(reader.selection?.anchor.quoted == "Kelp canopy loss")
        let saved = try #require(await reader.highlightSelection(.sage))
        #expect(saved.color == .sage)
        #expect(saved.section == "3. Results")
        #expect(saved.anchor == anchor("Kelp canopy loss", page: 3))
        #expect(reader.selection == nil)
        #expect(reader.highlighting.marks.map(\.id) == [saved.id])
        #expect(colors.lastColor == .sage)
        #expect(try await repository.highlights(for: paper).count == 1)
    }

    @Test func noteSavesInTheLastColorAndOpensTheSheetWhichEditsAndRemoves() async throws {
        let paper = try await makePaper()
        colors.lastColor = .sky
        let reader = makeReader(paper)
        await reader.open()
        select("Barrens expanded", page: 1, in: reader)
        await reader.noteSelection()
        let sheet = try #require(reader.note)
        #expect(sheet.color == .sky)
        #expect(sheet.section == "3. Results")
        #expect(sheet.pageLabel == "Page 2")
        sheet.note = "  Key number.  "
        sheet.section = "Results, north"
        sheet.color = .rose
        await sheet.save()
        #expect(reader.note == nil)
        let stored = try #require(try await repository.highlights(for: paper).first)
        #expect(stored.note == "Key number.")
        #expect(stored.section == "Results, north")
        #expect(stored.color == .rose)
        #expect(colors.lastColor == .rose)
        await reader.reloadHighlights()
        reader.highlighting.mediator.send(.markTapped(stored.id))
        let again = try #require(reader.note)
        #expect(again.note == "Key number.")
        again.section = "   "
        await again.save()
        #expect(try await repository.highlights(for: paper).first?.section == nil)
        await reader.reloadHighlights()
        reader.openNote(stored.id)
        await reader.note?.remove()
        #expect(reader.note == nil)
        #expect(try await repository.highlights(for: paper).isEmpty)
    }

    @Test func copyPutsTheQuoteOnTheClipboardAndASelectionIsHiddenWhileScrolling() async throws {
        let paper = try await makePaper()
        let reader = makeReader(paper)
        await reader.open()
        select("Kelp canopy loss", page: 3, in: reader)
        reader.highlighting.scrollBegan()
        #expect(reader.selection == nil)
        reader.highlighting.scrollEnded()
        #expect(reader.selection != nil)
        reader.copySelection()
        #expect(clipboard.text == "Kelp canopy loss")
        #expect(reader.selection == nil)
        #expect(try await repository.highlights(for: paper).isEmpty)
    }

    @Test func highlightsSurviveAModeSwitchAndTheListJumpsToOne() async throws {
        let paper = try await makePaper()
        let reader = makeReader(paper)
        await reader.open()
        select("Kelp canopy loss", page: 3, in: reader)
        let saved = try #require(await reader.highlightSelection(.yellow))
        reader.switchMode(to: .column)
        #expect(reader.highlighting.marks.map(\.id) == [saved.id])
        #expect(reader.selection == nil)
        reader.showHighlights()
        let coordinator = HighlightsCoordinator(papers: InMemoryPaperRepository(library: library), highlights: repository, open: { _, _ in }, close: {})
        let list = coordinator.makeViewModel(for: paper, open: { reader.openHighlight($0) }, close: { reader.showsHighlights = false })
        await list.load()
        #expect(reader.showsHighlights)
        list.select(try #require(list.rows.first))
        #expect(!reader.showsHighlights)
        #expect(reader.position == ReadingPosition(pageIndex: 3, anchor: saved.anchor, mode: .column))
        #expect(reader.showsJumpBack)
    }

    @Test func aReaderOpenedFromAHighlightStartsThere() async throws {
        let paper = try await makePaper()
        let start = anchor("Recovery was observed", page: 5)
        let reader = makeReader(paper, start: start)
        await reader.open()
        #expect(log.made.first?.opened == ReadingPosition(pageIndex: 5, anchor: start, mode: .reflowed))
    }

    @Test func theListSortsByPageFiltersByColorCopiesAndRemoves() async throws {
        let paper = try await makePaper()
        let other = try await makePaper()
        let late = try await repository.insert(HighlightDraft(paperID: paper, anchor: anchor("Management should", page: 11), section: "5. Conclusion", color: .yellow, note: "Policy."))
        let early = try await repository.insert(HighlightDraft(paperID: paper, anchor: anchor("We surveyed 12 sites", page: 1), section: nil, color: .rose, note: nil))
        _ = try await repository.insert(HighlightDraft(paperID: other, anchor: anchor("Elsewhere", page: 0), section: nil, color: .rose, note: nil))
        let clipboard = clipboard
        let model = HighlightsViewModel(
            paperID: paper,
            papers: InMemoryPaperRepository(library: library),
            highlights: repository,
            open: { _ in },
            close: {},
            copy: { clipboard.set($0) }
        )
        await model.load()
        #expect(model.title == "Kelp forest collapse")
        #expect(model.rows.map(\.id) == [early, late])
        #expect(model.meta(model.rows[0]) == "Page 2")
        #expect(model.meta(model.rows[1]) == "5. Conclusion · page 12")
        model.choose(.yellow)
        #expect(model.rows.map(\.id) == [late])
        model.copyAll()
        #expect(clipboard.text == "\u{201C}Management should\u{201D}\nPolicy.\n5. Conclusion · page 12")
        model.choose(nil)
        await model.remove(early)
        #expect(model.rows.map(\.id) == [late])
        #expect(try await repository.highlights(for: paper).map(\.id) == [late])
    }

    @Test func sectionFinderWalksBackToTheNearestHeading() async throws {
        let pages: [[(BlockKind, String)]] = [
            [(.heading, "2. Methods"), (.paragraph, "We surveyed twelve sites.")],
            [(.paragraph, "Each site was visited twice a year.")]
        ]
        struct Pages: TextExtracting {
            var pages: [[(BlockKind, String)]]

            func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
                let blocks = pages[page].enumerated().map { TextBlock(text: $1.1, kind: $1.0, bounds: .zero, order: $0) }
                return PageText(pageIndex: page, blocks: blocks, source: .pdfKit)
            }
        }
        let finder = HighlightSectionFinder(extractor: Pages(pages: pages), anchoring: TextAnchorService())
        let document = DocumentHandle(paperID: PaperID(), fileURL: URL(filePath: "/dev/null"))
        let found = await finder.section(for: TextAnchor(quoted: "visited twice", before: "", after: "", pageIndex: 1), in: document)
        #expect(found == "2. Methods")
    }
}
