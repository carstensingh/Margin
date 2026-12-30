// Checks that a jump in the reflowed model targets the page's first block and stays pinned.
import CoreGraphics
import Foundation
import Testing
@testable import Margin

private struct StubPageExtractor: TextExtracting {
    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        let blocks = (0..<3).map { index in
            TextBlock(
                text: "Page \(page) block \(index).",
                kind: .paragraph,
                bounds: CGRect(x: 40, y: 600 - 100 * CGFloat(index), width: 300, height: 60),
                order: index
            )
        }
        return PageText(pageIndex: page, blocks: blocks, source: .pdfKit)
    }
}

private struct ScriptedPageExtractor: TextExtracting {
    var pages: [[(BlockKind, String)]]
    var scripts: [String: [ScriptRun]] = [:]

    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        let blocks = pages[page].enumerated().map { index, entry in
            TextBlock(text: entry.1, kind: entry.0, bounds: CGRect(x: 40, y: 600 - 100 * CGFloat(index), width: 300, height: 60), order: index, scripts: scripts[entry.1] ?? [])
        }
        return PageText(pageIndex: page, blocks: blocks, source: .pdfKit)
    }
}

@MainActor
struct ReflowedReadingModelTests {
    private let silent = ReadingEvents(onSelection: { _ in }, onReferenceMention: { _ in }, onPositionChange: { _ in })

    private func scripted(_ pages: [[(BlockKind, String)]]) -> ReflowedReadingModel {
        let paper = PaperHandle(id: PaperID(), fileURL: URL(filePath: "/dev/null"), pageCount: pages.count)
        return ReflowedReadingModel(paper: paper, extractor: ScriptedPageExtractor(pages: pages), renderer: PageImageRenderer(), events: silent)
    }

    private func makeModel() -> ReflowedReadingModel {
        let paper = PaperHandle(id: PaperID(), fileURL: URL(filePath: "/dev/null"), pageCount: 6)
        let events = ReadingEvents(onSelection: { _ in }, onReferenceMention: { _ in }, onPositionChange: { _ in })
        return ReflowedReadingModel(paper: paper, extractor: StubPageExtractor(), renderer: PageImageRenderer(), events: events)
    }

    private func waitForPage(_ page: Int, in model: ReflowedReadingModel) async throws {
        for _ in 0..<200 where model.items[page] == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func jumpTargetsThePlaceholderUntilThePageLoads() {
        let model = makeModel()
        model.scroll(to: ReadingPosition(pageIndex: 3, anchor: nil, mode: .reflowed))
        #expect(model.jump?.id == ReflowedReadingModel.placeholderID(3))
        #expect(model.isPinned)
    }

    @Test func jumpWithARegionLandsOnThatFigureOrTable() async throws {
        let pages: [[(BlockKind, String)]] = [[(.paragraph, "First page.")], [(.paragraph, "Opening words."), (.table, "a b c"), (.paragraph, "Closing words.")]]
        let paper = PaperHandle(id: PaperID(), fileURL: URL(filePath: "/dev/null"), pageCount: 2)
        let highlights = ReadingHighlights()
        let model = ReflowedReadingModel(paper: paper, extractor: ScriptedPageExtractor(pages: pages), renderer: PageImageRenderer(), events: silent, highlights: highlights)
        await model.load(page: 1)
        highlights.pendingFocus = PageRect(pageIndex: 1, rect: CGRect(x: 40, y: 500, width: 300, height: 60))
        model.scroll(to: ReadingPosition(pageIndex: 1, anchor: nil, mode: .reflowed))
        let table = try #require(model.items[1]?.first { $0.kind == .table })
        #expect(model.jump?.id == table.id)
        #expect(highlights.pendingFocus == nil)
        model.scroll(to: ReadingPosition(pageIndex: 1, anchor: nil, mode: .reflowed))
        #expect(model.jump?.id == model.items[1]?.first?.id)
    }

    @Test func jumpLandsOnTheFirstBlockOfThePage() async throws {
        let model = makeModel()
        model.scroll(to: ReadingPosition(pageIndex: 3, anchor: nil, mode: .reflowed))
        try await waitForPage(3, in: model)
        let first = try #require(model.items[3]?.first)
        #expect(first.text.hasPrefix("Page 3 block 0"))
        #expect(model.jump?.id == first.id)
        #expect(model.topID == first.id)
    }

    @Test func neighbouringPageLoadsReassertThePinnedTarget() async throws {
        let model = makeModel()
        model.scroll(to: ReadingPosition(pageIndex: 3, anchor: nil, mode: .reflowed))
        try await waitForPage(3, in: model)
        let landed = try #require(model.jump)
        await model.load(page: 2)
        let reasserted = try #require(model.jump)
        #expect(reasserted.id == landed.id)
        #expect(reasserted.token > landed.token)
        model.visibleItemChanged(model.items[2]?.first?.id)
        #expect(model.topID == landed.id)
    }

    @Test func userScrollReleasesThePin() async throws {
        let model = makeModel()
        model.scroll(to: ReadingPosition(pageIndex: 3, anchor: nil, mode: .reflowed))
        try await waitForPage(3, in: model)
        model.userScrolled()
        #expect(model.jump == nil)
        #expect(!model.isPinned)
        await model.load(page: 4)
        #expect(model.jump == nil)
        let next = try #require(model.items[4]?.first?.id)
        model.visibleItemChanged(next)
        #expect(model.topID == next)
    }

    @Test func jumpWithAnAnchorLandsOnTheMatchingBlock() async throws {
        let model = makeModel()
        let anchor = TextAnchor(quoted: "Page 2 block 1.", before: "", after: "", pageIndex: 2)
        model.scroll(to: ReadingPosition(pageIndex: 2, anchor: anchor, mode: .reflowed))
        try await waitForPage(2, in: model)
        #expect(model.jump?.id == model.items[2]?.first { $0.text.contains("block 1") }?.id)
    }

    @Test func scriptRunsFollowTheirTextWhenParagraphsAreJoined() async {
        let pages: [[(BlockKind, String)]] = [
            [(.paragraph, "The function ZG(h) is multi-"), (.paragraph, "plied by PG and"), (.caption, "FIGURE 1 Zeros of ZG.")],
            [(.paragraph, "then by Jxy again.")]
        ]
        let scripts: [String: [ScriptRun]] = [
            "The function ZG(h) is multi-": [ScriptRun(range: 14..<15, kind: .subscript)],
            "plied by PG and": [ScriptRun(range: 10..<11, kind: .subscript)],
            "FIGURE 1 Zeros of ZG.": [ScriptRun(range: 19..<20, kind: .subscript)],
            "then by Jxy again.": [ScriptRun(range: 9..<11, kind: .superscript)]
        ]
        let paper = PaperHandle(id: PaperID(), fileURL: URL(filePath: "/dev/null"), pageCount: 2)
        let extractor = ScriptedPageExtractor(pages: pages, scripts: scripts)
        let model = ReflowedReadingModel(paper: paper, extractor: extractor, renderer: PageImageRenderer(), events: silent)
        await model.load(page: 0)
        await model.load(page: 1)
        let items = model.items[0] ?? []
        let text = items.first?.text ?? ""
        #expect(text == "The function ZG(h) is multiplied by PG and then by Jxy again.")
        let marked = (items.first?.scripts ?? []).map { String(Array(text)[$0.range]) }
        #expect(marked == ["G", "G", "xy"])
        #expect(items.first?.scripts.map(\.kind) == [.subscript, .subscript, .superscript])
        #expect(items.last?.scripts == [ScriptRun(range: 19..<20, kind: .subscript)])
    }

    @Test func blocksStoredWithoutScriptRunsStillDecode() throws {
        let stored = Data(#"{"text":"a","kind":"paragraph","bounds":[[0,0],[1,1]],"order":0}"#.utf8)
        #expect(try JSONDecoder().decode(TextBlock.self, from: stored).scripts.isEmpty)
        let block = TextBlock(text: "ZG", kind: .paragraph, bounds: .zero, order: 0, scripts: [ScriptRun(range: 1..<2, kind: .subscript)])
        #expect(try JSONDecoder().decode(TextBlock.self, from: JSONEncoder().encode(block)) == block)
    }

    @Test func sentenceContinuesPastACaptionAndTheCaptionFollowsIt() async {
        let model = scripted([[
            (.paragraph, "We washed the seeds at a concentration of"),
            (.caption, "FIGURE 2 Image of a seed."),
            (.paragraph, "sodium hypochlorite for 30 s."),
            (.paragraph, "Subsequently we rinsed them.")
        ]])
        await model.load(page: 0)
        let items = model.items[0] ?? []
        #expect(items.map(\.kind) == [.paragraph, .caption, .paragraph])
        #expect(items.first?.text == "We washed the seeds at a concentration of sodium hypochlorite for 30 s.")
    }

    @Test func finishedSentenceIsNotJoinedPastACaption() async {
        let model = scripted([[
            (.paragraph, "We washed the seeds."),
            (.caption, "FIGURE 2 Image of a seed."),
            (.paragraph, "then nothing happened."),
            (.paragraph, "The steps were"),
            (.paragraph, "1. Wash the seeds.")
        ]])
        await model.load(page: 0)
        #expect(model.items[0]?.map(\.kind) == [.paragraph, .caption, .paragraph, .paragraph, .paragraph])
    }

    @Test func sentenceIsNotJoinedAcrossAnEquation() async {
        let model = scripted([[
            (.paragraph, "Given a cone K, set"),
            (.equation, "x = y + 1 (1)"),
            (.paragraph, "where y is real.")
        ]])
        await model.load(page: 0)
        #expect(model.items[0]?.map(\.kind) == [.paragraph, .equation, .paragraph])
    }

    @Test(arguments: [[0, 1], [1, 0]])
    func sentenceContinuesAcrossAPageBreakInEitherLoadOrder(order: [Int]) async {
        let model = scripted([
            [(.paragraph, "First paragraph."), (.paragraph, "The experimental units"), (.caption, "FIGURE 1 A dish.")],
            [(.caption, "FIGURE 2 Another dish."), (.paragraph, "90 mm petri dishes."), (.paragraph, "Next paragraph.")]
        ])
        for page in order {
            await model.load(page: page)
        }
        #expect(model.items[0]?.map(\.text) == ["First paragraph.", "The experimental units 90 mm petri dishes.", "FIGURE 1 A dish."])
        #expect(model.items[1]?.map(\.text) == ["FIGURE 2 Another dish.", "Next paragraph."])
        let anchor = TextAnchor(quoted: "experimental units 90 mm", before: "", after: "", pageIndex: 0)
        #expect(model.highlightRects(for: anchor).map(\.pageIndex) == [0, 1])
    }

    @Test(arguments: [[0, 1, 2], [2, 1, 0], [0, 2, 1], [1, 2, 0]])
    func sentenceContinuesThroughAPageThatHoldsOnlyItsMiddle(order: [Int]) async {
        let model = scripted([
            [(.paragraph, "We placed the")],
            [(.caption, "FIGURE 1 A dish."), (.paragraph, "seeds in dishes and the")],
            [(.paragraph, "units were watered."), (.paragraph, "Next paragraph.")]
        ])
        for page in order {
            await model.load(page: page)
        }
        #expect(model.items[0]?.map(\.text) == ["We placed the seeds in dishes and the units were watered."])
        #expect(model.items[1]?.map(\.text) == ["FIGURE 1 A dish."])
        #expect(model.items[2]?.map(\.text) == ["Next paragraph."])
    }

    @Test func footnoteCitationNeedsAWordBeforeTheMarkerAndNoDigitAfterIt() {
        let model = scripted([[]])
        let cited = "Hypothesis H1 holds and the effect1 is large."
        let range = model.citation(of: "1", in: cited)
        #expect(range.map { String(cited[..<$0.lowerBound]).hasSuffix("effect") } == true)
        #expect(model.citation(of: "1", in: "Hypothesis H1 holds in 2011.") == nil)
        #expect(model.citation(of: "1", in: "The effect12 is large.") == nil)
        #expect(model.citation(of: "*", in: "Correspondence.* Other") != nil)
    }

    @Test func pageThatCannotBeExtractedOrRenderedBecomesAnUnshownPageItem() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: URL(filePath: "/dev/null"), pageCount: 3)
        let extractor = CountingTextExtractor(failure: .recognitionFailed(1))
        let model = ReflowedReadingModel(paper: paper, extractor: extractor, renderer: PageImageRenderer(), events: silent)
        await model.load(page: 1)
        let items = try #require(model.items[1])
        #expect(items.count == 1)
        #expect(items[0].isPage)
        #expect(items[0].text == "Page 2")
        #expect(model.unshown == [items[0].id])
        model.scroll(to: ReadingPosition(pageIndex: 1, anchor: nil, mode: .reflowed))
        #expect(model.jump?.id == items[0].id)
    }

    @Test func sentencesAreNotJoinedAcrossAPageThatWasNotExtracted() async throws {
        struct MiddlePageFails: TextExtracting {
            func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
                guard page != 1 else { throw ExtractionError.recognitionFailed(1) }
                let text = page == 0 ? "The sample was heated until the" : "mixture turned clear and was cooled."
                let block = TextBlock(text: text, kind: .paragraph, bounds: CGRect(x: 40, y: 600, width: 300, height: 60), order: 0)
                return PageText(pageIndex: page, blocks: [block], source: .pdfKit)
            }
        }
        let paper = PaperHandle(id: PaperID(), fileURL: URL(filePath: "/dev/null"), pageCount: 3)
        let model = ReflowedReadingModel(paper: paper, extractor: MiddlePageFails(), renderer: PageImageRenderer(), events: silent)
        for page in 0..<3 {
            await model.load(page: page)
        }
        #expect(model.items[0]?.first?.text == "The sample was heated until the")
        #expect(model.items[2]?.first?.text == "mixture turned clear and was cooled.")
    }

    @Test func aDriftedHighlightIsDrawnInTheParagraphItsContextPointsTo() async throws {
        let model = scripted([[
            (.paragraph, "The seeds were counted by hand."),
            (.paragraph, "Later the seeds were weighed twice.")
        ]])
        await model.load(page: 0)
        let items = try #require(model.items[0])
        let anchor = TextAnchor(quoted: "the seeds were", before: "Afterwards. Later ", after: " weighed two times", pageIndex: 0)
        model.highlights.marks = [HighlightSnapshot(id: HighlightID(), paperID: model.paper.id, anchor: anchor, section: nil, color: .yellow, note: nil, dateCreated: .now, dateModified: .now)]
        #expect(model.marks(for: items[0]).isEmpty)
        #expect(model.marks(for: items[1]).count == 1)
    }

    @Test func aTargetSeenBeforeTheJumpChangeStillGetsItsCorrections() {
        let budget = ReflowedLandingBudget()
        let first = ReflowedJump(id: "a", token: 1, character: nil)
        let second = ReflowedJump(id: "a", token: 2, character: nil)
        #expect(budget.spend(for: first))
        budget.finish(for: first)
        #expect(!budget.spend(for: first))
        #expect(budget.spend(for: second))
        #expect(!budget.isSettled(second, at: 80))
        budget.seen(80.4, for: second)
        #expect(budget.isSettled(second, at: 80))
        budget.seen(4477, for: second)
        #expect(!budget.isSettled(second, at: 80))
    }
}
