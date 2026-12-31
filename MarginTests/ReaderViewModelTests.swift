// Checks opening, mode switching, bookmark placement, jumps and the return stack of the reader view model.
import CoreGraphics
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

    private func makeModel(
        _ paper: PaperID,
        pages: Int? = 9,
        section: String? = "2. Methods",
        papers: (any PaperRepository)? = nil,
        bookmarks: (any BookmarkRepository)? = nil,
        references: ReferenceResolver? = nil,
        hasOutline: Bool = false,
        highlighting: ReadingHighlights = ReadingHighlights(),
        closed: @escaping @MainActor () -> Void = {}
    ) -> ReaderViewModel {
        ReaderViewModel(
            paperID: paper,
            papers: papers ?? InMemoryPaperRepository(library: library),
            bookmarks: bookmarks ?? InMemoryBookmarkRepository(library: library),
            files: StubPaperFiles(),
            pages: StubPageCounter(count: pages),
            factory: StubReadingStrategyFactory(log: log),
            sections: StubSectionFinder(name: section),
            preferences: settings,
            lastPositions: lastPositions,
            appearance: ReadingAppearance(),
            highlights: InMemoryHighlightRepository(library: library),
            highlightSections: StubHighlightSectionFinder(name: nil),
            colors: DefaultsHighlightColorMemory(suiteName: "reader-view-model-tests"),
            highlighting: highlighting,
            references: references,
            hasOutline: { _ in hasOutline },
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
        try await library.updatePaper(paper, .lastOpened(.distantPast))
        let model = makeModel(paper)
        await model.open()
        #expect(model.mode == .column)
        #expect(log.made.map(\.mode) == [.column])
        #expect(log.made[0].opened == ReadingPosition(pageIndex: 0, anchor: nil, mode: .column))
        #expect(model.readingView != nil)
        #expect(await library.paper(paper)?.lastOpened != .distantPast)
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

    @Test func aFailedBookmarkSaveShowsANoticeAndKeepsTheReaderOpen() async throws {
        var closed = 0
        let paper = try await makePaper()
        let model = makeModel(paper, bookmarks: FailingBookmarkRepository()) { closed += 1 }
        await model.open()
        await model.placeBookmark()
        #expect(model.notice == UserMessage(title: "Bookmark can't be saved", detail: nil))
        #expect(model.failure == nil)
        model.dismissNotice()
        #expect(model.notice == nil)
        #expect(closed == 0)
        #expect(model.readingView != nil)
    }

    @Test func aFailedLastOpenedWriteStillOpensThePaper() async throws {
        let paper = try await makePaper()
        let papers = LastOpenedFailingPaperRepository(wrapped: InMemoryPaperRepository(library: library))
        let model = makeModel(paper, papers: papers)
        await model.open()
        #expect(model.failure == nil)
        #expect(model.notice == nil)
        #expect(model.readingView != nil)
        let stored = await library.paper(paper)
        #expect(stored?.lastOpened == nil)
    }

    @Test func scrollingAScreenAwayFromTheBookmarkShowsThePillAndTheSheetJumpBackClearsIt() async throws {
        let paper = try await makePaper()
        let model = makeModel(paper)
        await model.open()
        let marked = ReadingPosition(pageIndex: 1, anchor: anchor("first place", page: 1), mode: .reflowed)
        model.moved(to: marked)
        model.highlighting.mediator.send(.leftLanding)
        #expect(!model.showsJumpBack)
        await model.placeBookmark()
        #expect(model.highlighting.landings == 1)
        let away = ReadingPosition(pageIndex: 3, anchor: anchor("second place", page: 3), mode: .reflowed)
        model.moved(to: away)
        model.highlighting.mediator.send(.leftLanding)
        #expect(model.showsJumpBack)
        #expect(model.jumpBackLabel == "Back to bookmark · page 2")
        model.highlighting.mediator.send(.leftLanding)
        #expect(model.returnStack.saved == [marked])
        model.returnToBookmark()
        #expect(model.position == marked)
        #expect(!model.showsJumpBack)
        model.moved(to: away)
        model.highlighting.mediator.send(.leftLanding)
        #expect(model.showsJumpBack)
        model.returnFromJump()
        #expect(model.position == marked)
        #expect(!model.showsJumpBack)
    }

    @Test func theSheetJumpBackKeepsOlderPlacesToReturnTo() async throws {
        let paper = try await makePaper()
        let model = makeModel(paper)
        await model.open()
        let marked = ReadingPosition(pageIndex: 1, anchor: anchor("first place", page: 1), mode: .reflowed)
        model.moved(to: marked)
        await model.placeBookmark()
        let reading = ReadingPosition(pageIndex: 4, anchor: anchor("reading here", page: 4), mode: .reflowed)
        model.moved(to: reading)
        model.jump(toSection: anchor("3. Results", page: 6))
        #expect(model.returnStack.saved == [reading])
        model.returnToBookmark()
        #expect(model.position == marked)
        #expect(model.returnStack.saved == [reading])
        model.returnFromJump()
        #expect(model.position == reading)
        #expect(!model.showsJumpBack)
    }

    @Test func theToolbarJumpAfterScrollingAwayReturnsToThePlaceLeft() async throws {
        let paper = try await makePaper()
        let model = makeModel(paper)
        await model.open()
        let marked = ReadingPosition(pageIndex: 1, anchor: anchor("first place", page: 1), mode: .reflowed)
        model.moved(to: marked)
        await model.placeBookmark()
        let away = ReadingPosition(pageIndex: 6, anchor: anchor("second place", page: 6), mode: .reflowed)
        model.moved(to: away)
        model.highlighting.mediator.send(.leftLanding)
        model.jumpToBookmark()
        #expect(model.position == marked)
        #expect(model.returnStack.saved == [away])
        #expect(model.jumpBackLabel == "Back to page 7")
    }

    @Test func aMentionOpensThePopupAndGoToStaysInTheViewWithThePill() async throws {
        let paper = try await makePaper()
        let rect = CGRect(x: 40, y: 220, width: 300, height: 200)
        let locator = StubReferenceLocator(location: .found(kind: .figure, pageIndex: 5, bounds: rect))
        let highlighting = ReadingHighlights()
        let model = makeModel(paper, references: ReferenceResolver(locator: locator, extractor: CountingTextExtractor()), highlighting: highlighting)
        await model.open()
        let start = ReadingPosition(pageIndex: 2, anchor: anchor("reading here", page: 2), mode: .reflowed)
        model.moved(to: start)
        await model.mentionTapped(ReferenceMention(kind: .figure, label: "Figure 2", pageIndex: 2))
        #expect(model.popup?.title == "Figure 2 · page 6")
        #expect(model.popup?.action == "Go to figure")
        model.goToReference()
        #expect(model.popup == nil)
        #expect(model.mode == .reflowed)
        #expect(log.made.map(\.mode) == [.reflowed])
        #expect(highlighting.pendingFocus == PageRect(pageIndex: 5, rect: rect))
        #expect(model.jumpBackLabel == "Back to page 3")
        model.returnFromJump()
        #expect(model.position == start)
        #expect(model.mode == .reflowed)
    }

    @Test func theFiguresButtonFollowsTheListAndARowOpensItsPopup() async throws {
        let paper = try await makePaper()
        let locator = StubReferenceLocator(location: .unknown(pageIndex: 0))
        let bare = makeModel(paper, references: ReferenceResolver(locator: locator, extractor: CountingTextExtractor()))
        await bare.open()
        #expect(!bare.figuresEnabled)
        bare.showFigures()
        #expect(!bare.showsFigures)
        let none = makeModel(paper)
        await none.open()
        #expect(!none.figuresEnabled)
        let model = makeModel(paper, references: ReferenceResolver(locator: locator, extractor: FigurePageExtractor()))
        await model.open()
        #expect(model.figuresEnabled)
        #expect(model.figureEntries.first?.label == "Figure")
        model.showFigures()
        #expect(model.showsFigures)
        let entry = try #require(model.figureEntries.first)
        model.openFigure(entry)
        #expect(!model.showsFigures)
        #expect(model.popup?.title == entry.popup.title)
        #expect(model.popup?.action == "Go to figure")
        #expect(!model.showsJumpBack)
    }

    @Test func cropsOpenThePopupAndCloseLeavesNoPill() async throws {
        let paper = try await makePaper()
        let locator = StubReferenceLocator(location: .unknown(pageIndex: 0))
        let highlighting = ReadingHighlights()
        let model = makeModel(paper, references: ReferenceResolver(locator: locator, extractor: CountingTextExtractor()), highlighting: highlighting)
        await model.open()
        highlighting.mediator.send(.cropTapped(ReadingCrop(kind: .equation, pageIndex: 3, bounds: CGRect(x: 1, y: 2, width: 30, height: 10), caption: nil, text: "a = b (1)")))
        #expect(model.popup?.title == "Equation 1 · page 4")
        #expect(model.popup?.action == nil)
        model.closePopup()
        #expect(model.popup == nil)
        #expect(!model.showsJumpBack)
        highlighting.mediator.send(.cropTapped(ReadingCrop(kind: .figure, pageIndex: 3, bounds: CGRect(x: 1, y: 2, width: 30, height: 10), caption: nil, text: "")))
        #expect(model.popup?.title == "Figure · page 4")
        #expect(model.popup?.caption == nil)
        #expect(model.popup?.action == nil)
    }

    @Test func theOutlineButtonFollowsTheEntriesAndASectionJumpArmsThePill() async throws {
        let paper = try await makePaper()
        let heading = anchor("3. Results", page: 6)
        let full = makeModel(paper, hasOutline: true)
        await full.open()
        #expect(full.outlineEnabled)
        #expect(full.paper != nil)
        let start = ReadingPosition(pageIndex: 1, anchor: anchor("reading here", page: 1), mode: .reflowed)
        full.moved(to: start)
        full.showsOutline = true
        full.jump(toSection: heading)
        #expect(!full.showsOutline)
        #expect(full.position == ReadingPosition(pageIndex: 6, anchor: heading, mode: .reflowed))
        #expect(full.jumpBackLabel == "Back to page 2")
        full.returnFromJump()
        #expect(full.position == start)
        full.jump(toSection: TextAnchor(quoted: "", before: "", after: "", pageIndex: 4))
        #expect(full.position == ReadingPosition(pageIndex: 4, anchor: nil, mode: .reflowed))
        let empty = makeModel(paper, hasOutline: false)
        await empty.open()
        #expect(!empty.outlineEnabled)
        let none = makeModel(paper)
        await none.open()
        #expect(!none.outlineEnabled)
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

    @Test func aNewPaperOpensInTheDefaultViewAndAnOpenedPaperKeepsItsOwn() async throws {
        settings.defaultView = .column
        let paper = try await makePaper()
        let first = makeModel(paper)
        await first.open()
        #expect(first.mode == .column)
        #expect(log.made.last?.mode == .column)
        let stored = await library.paper(paper)
        #expect(stored?.preferredReadingMode == .column)
        first.switchMode(to: .reflowed)
        try await eventually { await library.paper(paper)?.preferredReadingMode == .reflowed }
        let second = makeModel(paper)
        await second.open()
        #expect(second.mode == .reflowed)
    }

    @Test func columnViewReopensAtTheLastPosition() async throws {
        settings.defaultView = .column
        settings.openPapersAt = .lastPosition
        let paper = try await makePaper()
        let first = makeModel(paper)
        await first.open()
        let left = ReadingPosition(pageIndex: 4, anchor: anchor("urchin density rose", page: 4), mode: .column)
        first.moved(to: left)
        let second = makeModel(paper)
        await second.open()
        #expect(log.made.last?.opened == left)
    }

    @Test func readingFontAndTextSizeComeFromSettings() async throws {
        settings.readingFont = .georgia
        settings.textSize = .points22
        let model = makeModel(try await makePaper())
        #expect(model.appearance.face == ReadingFace(regular: "Georgia", bold: "Georgia-Bold"))
        #expect(model.appearance.textSize == 22)
        #expect(ReadingFontChoice.charter.face == .charter)
        #expect(ReadingFontChoice.newYork.face == ReadingFace(regular: nil, bold: nil))
        #expect(ReadingFontChoice.iowanOldStyle.face.bold == "IowanOldStyle-Bold")
    }

    @Test func scannedPagesAreNotRecognizedWhenTheSettingIsNever() async throws {
        struct Pages: TextExtracting {
            func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
                PageText(pageIndex: page, blocks: [], source: page == 0 ? .pdfKit : .vision)
            }
        }
        let extractor = ScanPreferenceExtractor(wrapped: Pages(), preferences: settings)
        let document = DocumentHandle(paperID: PaperID(), fileURL: URL(filePath: "/dev/null"))
        #expect(try await extractor.extract(page: 1, of: document).source == .vision)
        settings.scannedPDFs = .never
        #expect(try await extractor.extract(page: 0, of: document).source == .pdfKit)
        await #expect(throws: ExtractionError.recognitionFailed(1)) {
            try await extractor.extract(page: 1, of: document)
        }
        settings.scannedPDFs = .askEachTime
        #expect(try await extractor.extract(page: 1, of: document).source == .vision)
    }

    @Test func leavingCallsTheCoordinator() async throws {
        var closed = 0
        let model = makeModel(try await makePaper()) { closed += 1 }
        model.leave()
        #expect(closed == 1)
    }
}
