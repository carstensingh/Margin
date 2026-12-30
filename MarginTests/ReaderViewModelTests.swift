// Checks opening, mode switching, bookmark placement, jumps and the return stack of the reader view model.
import Foundation
import Testing
@testable import Margin

@MainActor
struct ReaderViewModelTests {
    private let library = InMemoryLibrary()
    private let log = StubStrategyLog()
    private let suite = "reader-tests-\(UUID().uuidString)"

    private var settings: AppSettings {
        AppSettings(suiteName: suite)
    }

    private var lastPositions: DefaultsLastPositionStore {
        DefaultsLastPositionStore(suiteName: suite)
    }

    private func anchor(_ words: String, page: Int) -> TextAnchor {
        TextAnchor(quoted: words, before: "", after: "", pageIndex: page)
    }

    private func makePaper() async throws -> PaperID {
        let draft = PaperDraft(
            title: "Kelp",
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

    private func makeModel(_ paper: PaperID, pages: Int? = 9, section: String? = "2. Methods", closed: @escaping @MainActor () -> Void = {}) -> ReaderViewModel {
        ReaderViewModel(
            paperID: paper,
            papers: InMemoryPaperRepository(library: library),
            bookmarks: InMemoryBookmarkRepository(library: library),
            files: StubPaperFiles(),
            pages: StubPageCounter(count: pages),
            factory: StubReadingStrategyFactory(log: log),
            sections: StubSectionFinder(name: section),
            preferences: settings,
            lastPositions: lastPositions,
            appearance: ReadingAppearance(),
            close: closed
        )
    }

    private func eventually(_ condition: @MainActor () async -> Bool) async throws {
        for _ in 0..<200 {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(5))
        }
        Issue.record("Condition was not met in time")
    }

    @Test func openingStartsAtPageOneInThePreferredModeAndRecordsLastOpened() async throws {
        let paper = try await makePaper()
        try await library.updatePaper(paper, .preferredReadingMode(.column))
        let model = makeModel(paper)
        await model.open()
        #expect(model.mode == .column)
        #expect(log.made.map(\.mode) == [.column])
        #expect(log.made[0].opened == ReadingPosition(pageIndex: 0, anchor: nil, mode: .column))
        #expect(model.readingView != nil)
        #expect(await library.paper(paper)?.lastOpened != nil)
        #expect(model.failure == nil)
    }

    @Test func openingStartsAtTheBookmark() async throws {
        let paper = try await makePaper()
        _ = try await library.placeBookmark(BookmarkDraft(pageIndex: 5, anchorText: "urchin density rose", anchorBefore: "", readingMode: .column), for: paper)
        let model = makeModel(paper)
        await model.open()
        #expect(log.made[0].opened == ReadingPosition(pageIndex: 5, anchor: anchor("urchin density rose", page: 5), mode: .reflowed))
        #expect(model.bookmarkLabel == "Page 6 · 2. Methods")
        #expect(!model.showsJumpBack)
    }

    @Test func aPaperThatCannotBeOpenedReportsAFailureAndCloses() async throws {
        var closed = 0
        let paper = try await makePaper()
        let model = makeModel(paper, pages: nil) { closed += 1 }
        await model.open()
        #expect(model.failure == UserMessage(title: "This paper can't be opened", detail: nil))
        #expect(model.readingView == nil)
        model.dismissFailure()
        #expect(closed == 1)
    }

    @Test func switchingModeKeepsThePositionAndSavesTheChoice() async throws {
        let paper = try await makePaper()
        let model = makeModel(paper)
        await model.open()
        let here = ReadingPosition(pageIndex: 3, anchor: anchor("canopy cover fell", page: 3), mode: .reflowed)
        model.moved(to: here)
        model.switchMode(to: .column)
        #expect(model.mode == .column)
        #expect(log.made.map(\.mode) == [.reflowed, .column])
        #expect(log.made[1].opened == ReadingPosition(pageIndex: 3, anchor: here.anchor, mode: .column))
        try await eventually { await library.paper(paper)?.preferredReadingMode == .column }
        model.switchMode(to: .reflowed)
        #expect(log.made[2].opened == here)
        let before = model.viewToken
        model.switchMode(to: .reflowed)
        #expect(model.viewToken == before)
    }

    @Test func positionsReportedByAReplacedStrategyAreIgnored() async throws {
        let paper = try await makePaper()
        let model = makeModel(paper)
        await model.open()
        model.moved(to: ReadingPosition(pageIndex: 2, anchor: nil, mode: .reflowed))
        model.switchMode(to: .column)
        model.moved(to: ReadingPosition(pageIndex: 7, anchor: nil, mode: .reflowed))
        #expect(model.position == ReadingPosition(pageIndex: 2, anchor: nil, mode: .column))
    }

    @Test func aModeRequestFromThePageOpensThatPageInTheOtherMode() async throws {
        let paper = try await makePaper()
        let model = makeModel(paper)
        await model.open()
        let requested = ReadingPosition(pageIndex: 4, anchor: nil, mode: .column)
        log.made[0].events?.onModeRequest(requested)
        try await eventually { model.mode == .column }
        #expect(log.made.last?.opened == requested)
    }

    @Test func placingTheBookmarkStoresTheCurrentPosition() async throws {
        let paper = try await makePaper()
        let model = makeModel(paper)
        await model.open()
        #expect(model.bookmark == nil)
        #expect(model.bookmarkLabel == nil)
        model.moved(to: ReadingPosition(pageIndex: 6, anchor: anchor("southern sites showed", page: 6), mode: .reflowed))
        await model.placeBookmark()
        let stored = await library.bookmark(for: paper)
        #expect(stored?.pageIndex == 6)
        #expect(stored?.anchorText == "southern sites showed")
        #expect(stored?.readingMode == .reflowed)
        #expect(model.bookmark == stored)
        #expect(model.bookmarkLabel == "Page 7 · 2. Methods")
    }

    @Test func jumpingToTheBookmarkShowsThePillAndThePillReturns() async throws {
        let paper = try await makePaper()
        let model = makeModel(paper)
        await model.open()
        let marked = ReadingPosition(pageIndex: 1, anchor: anchor("first place", page: 1), mode: .reflowed)
        model.moved(to: marked)
        await model.placeBookmark()
        model.jumpToBookmark()
        #expect(!model.showsJumpBack)
        let away = ReadingPosition(pageIndex: 7, anchor: anchor("second place", page: 7), mode: .reflowed)
        model.moved(to: away)
        model.jumpToBookmark()
        #expect(log.made[0].scrolled == [marked])
        #expect(model.position == marked)
        #expect(model.returnStack.saved == [away])
        #expect(model.showsJumpBack)
        #expect(model.jumpBackLabel == "Back to page 8")
        model.returnFromJump()
        #expect(log.made[0].scrolled == [marked, away])
        #expect(model.position == away)
        #expect(!model.showsJumpBack)
    }

    @Test func detoursUnwindInOrderAndNameTheBookmarkWhenItIsTheTarget() async throws {
        let paper = try await makePaper()
        let model = makeModel(paper)
        await model.open()
        let start = ReadingPosition(pageIndex: 2, anchor: nil, mode: .reflowed)
        model.moved(to: start)
        await model.placeBookmark()
        let first = ReadingPosition(pageIndex: 5, anchor: nil, mode: .reflowed)
        let second = ReadingPosition(pageIndex: 8, anchor: nil, mode: .column)
        model.detour(to: first)
        #expect(model.showsJumpBack)
        #expect(model.jumpBackLabel == "Back to bookmark · page 3")
        model.detour(to: second)
        #expect(model.mode == .column)
        #expect(model.returnStack.saved == [start, first])
        #expect(model.jumpBackLabel == "Back to page 6")
        model.returnFromJump()
        #expect(model.position == first)
        #expect(model.mode == .reflowed)
        #expect(model.showsJumpBack)
        model.returnFromJump()
        #expect(model.position == start)
        #expect(!model.showsJumpBack)
        model.returnFromJump()
        #expect(model.position == start)
    }

    @Test func lastPositionChoiceIgnoresTheBookmark() async throws {
        let paper = try await makePaper()
        settings.openPapersAt = .lastPosition
        let first = makeModel(paper)
        await first.open()
        first.moved(to: ReadingPosition(pageIndex: 2, anchor: nil, mode: .reflowed))
        await first.placeBookmark()
        first.moved(to: ReadingPosition(pageIndex: 7, anchor: nil, mode: .reflowed))
        let second = makeModel(paper)
        await second.open()
        #expect(log.made.last?.opened?.pageIndex == 7)
    }

    @Test func deletingAPaperForgetsItsLastPosition() async throws {
        let paper = try await makePaper()
        let kept = try await makePaper()
        let position = ReadingPosition(pageIndex: 3, anchor: nil, mode: .reflowed)
        lastPositions.save(position, for: paper)
        lastPositions.save(position, for: kept)
        let sweeper = LastPositionSweeper(papers: InMemoryPaperRepository(library: library), lastPositions: lastPositions)
        let sweep = Task { await sweeper.run() }
        try await Task.sleep(for: .milliseconds(50))
        try await library.deletePaper(paper)
        try await eventually { lastPositions.position(for: paper) == nil }
        #expect(lastPositions.position(for: kept) == position)
        sweep.cancel()
    }

    @Test func textSizeStepsThroughTheSettingsChoicesAndIsStored() async throws {
        let paper = try await makePaper()
        let model = makeModel(paper)
        #expect(model.textSizeLabel == "18 pt")
        #expect(settings.textSize == .dynamicType)
        model.enlargeText()
        #expect(model.textSizeLabel == "20 pt")
        #expect(settings.textSize == .points20)
        #expect(model.appearance.textScale == 20.0 / 18.0)
        model.enlargeText()
        model.enlargeText()
        #expect(settings.textSize == .points22)
        #expect(!model.canEnlargeText)
        for _ in 0..<5 { model.shrinkText() }
        #expect(settings.textSize == .points16)
        #expect(!model.canShrinkText)
        #expect(makeModel(paper).textSizeLabel == "16 pt")
    }

    @Test func aPaperWithoutABookmarkReopensAtItsLastPosition() async throws {
        let paper = try await makePaper()
        let first = makeModel(paper)
        await first.open()
        let left = ReadingPosition(pageIndex: 6, anchor: anchor("where reading stopped", page: 6), mode: .reflowed)
        first.moved(to: left)
        first.switchMode(to: .column)
        try await eventually { await library.paper(paper)?.preferredReadingMode == .column }
        let second = makeModel(paper)
        await second.open()
        #expect(log.made.last?.opened == ReadingPosition(pageIndex: 6, anchor: left.anchor, mode: .column))
    }

    @Test func theBookmarkWinsOverTheLastPosition() async throws {
        let paper = try await makePaper()
        let first = makeModel(paper)
        await first.open()
        first.moved(to: ReadingPosition(pageIndex: 2, anchor: nil, mode: .reflowed))
        await first.placeBookmark()
        first.moved(to: ReadingPosition(pageIndex: 7, anchor: nil, mode: .reflowed))
        let second = makeModel(paper)
        await second.open()
        #expect(log.made.last?.opened?.pageIndex == 2)
    }

    @Test func aStoredPositionBeyondTheLastPageIsIgnored() async throws {
        let paper = try await makePaper()
        lastPositions.save(ReadingPosition(pageIndex: 40, anchor: nil, mode: .reflowed), for: paper)
        let model = makeModel(paper)
        await model.open()
        #expect(log.made.last?.opened?.pageIndex == 0)
        lastPositions.forget(paper)
        #expect(lastPositions.position(for: paper) == nil)
    }

    @Test func leavingCallsTheCoordinator() async throws {
        var closed = 0
        let model = makeModel(try await makePaper()) { closed += 1 }
        model.leave()
        #expect(closed == 1)
    }
}
