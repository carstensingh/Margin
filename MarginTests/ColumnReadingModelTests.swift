// Checks column stepping, the step label rule and the page image density of the column model.
import CoreGraphics
import Foundation
import Synchronization
import Testing
@testable import Margin

private struct TwoColumnExtractor: TextExtracting {
    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        var blocks: [TextBlock] = []
        for column in 0..<2 {
            for row in 0..<3 {
                let bounds = CGRect(x: 50 + 260 * CGFloat(column), y: 500 - 150 * CGFloat(row), width: 230, height: 130)
                let text = "Page \(page) column \(column) block \(row) with enough words to be a paragraph."
                blocks.append(TextBlock(text: text, kind: .paragraph, bounds: bounds, order: blocks.count))
            }
        }
        return PageText(pageIndex: page, blocks: blocks, source: .pdfKit)
    }
}

private struct LongBlockExtractor: TextExtracting {
    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        let long = (0..<120).map { "w\($0)" }.joined(separator: " ")
        return PageText(pageIndex: page, blocks: [
            TextBlock(text: long, kind: .paragraph, bounds: CGRect(x: 50, y: 200, width: 400, height: 400), order: 0),
            TextBlock(text: "lower block with enough words to be a paragraph here.", kind: .paragraph, bounds: CGRect(x: 50, y: 100, width: 400, height: 60), order: 1)
        ], source: .pdfKit)
    }
}

private struct SourcedExtractor: TextExtracting {
    let source: TextSource

    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        let words = (0..<60).map { "p\(page)w\($0)" }.joined(separator: " ")
        return PageText(pageIndex: page, blocks: [
            TextBlock(text: words, kind: .paragraph, bounds: CGRect(x: 50, y: 200, width: 400, height: 240), order: 0)
        ], source: source)
    }
}

private final class PositionRecorder: Sendable {
    private let seen = Mutex<[ReadingPosition]>([])

    var positions: [ReadingPosition] {
        seen.withLock { $0 }
    }

    func add(_ position: ReadingPosition) {
        seen.withLock { $0.append(position) }
    }
}

@MainActor
private final class LandingCounter: ReadingColleague {
    var left = 0

    func receive(_ message: ReadingMessage) {
        if message == .leftLanding { left += 1 }
    }
}

@MainActor
struct ColumnReadingModelTests {
    private func makeModel(pages: Int = 2) -> ColumnReadingModel {
        let paper = PaperHandle(id: PaperID(), fileURL: URL(filePath: "/dev/null"), pageCount: pages)
        let events = ReadingEvents(onReferenceMention: { _ in }, onPositionChange: { _ in })
        return ColumnReadingModel(paper: paper, extractor: TwoColumnExtractor(), renderer: PageImageRenderer(), events: events)
    }

    private func settle(_ model: ColumnReadingModel, steps: Int) async throws {
        for _ in 0..<400 where model.stepCount < steps {
            try await Task.sleep(for: .milliseconds(5))
        }
        try #require(model.stepCount >= steps)
    }

    @Test func stepLabelNamesTheNextColumnThenTheNextPageThenHides() async throws {
        let model = makeModel()
        model.show(ReadingPosition(pageIndex: 0, anchor: nil, mode: .column))
        try await settle(model, steps: 1)
        #expect(model.regions.count == 2)
        #expect(model.stepLabel == "Next column")
        model.stepForward()
        #expect(model.regionIndex == 1)
        #expect(model.stepLabel == "Next page")
        model.stepForward()
        try await settle(model, steps: 3)
        #expect(model.pageIndex == 1)
        #expect(model.regionIndex == 0)
        #expect(model.stepLabel == "Next column")
        model.stepForward()
        #expect(model.stepLabel == nil)
        model.stepForward()
        #expect(model.pageIndex == 1)
        #expect(model.regionIndex == 1)
    }

    @Test func previousLabelNamesTheEarlierColumnThenTheEarlierPageAndHidesAtTheStart() async throws {
        let model = makeModel()
        model.show(ReadingPosition(pageIndex: 0, anchor: nil, mode: .column))
        try await settle(model, steps: 1)
        #expect(model.previousLabel == nil)
        model.stepForward()
        #expect(model.previousLabel == "Previous column")
        model.stepForward()
        try await settle(model, steps: 3)
        #expect(model.pageIndex == 1)
        #expect(model.previousLabel == "Previous page")
        model.stepBackward()
        try await settle(model, steps: 4)
        #expect(model.pageIndex == 0)
        #expect(model.regionIndex == 1)
        #expect(model.previousLabel == "Previous column")
        #expect(model.stepLabel == "Next page")
        model.stepBackward()
        #expect(model.previousLabel == nil)
        #expect(model.stepLabel == "Next column")
    }

    @Test func steppingBackAcrossAPageLandsOnItsLastColumn() async throws {
        let model = makeModel()
        model.show(ReadingPosition(pageIndex: 1, anchor: nil, mode: .column))
        try await settle(model, steps: 1)
        #expect(model.pageIndex == 1)
        model.stepBackward()
        try await settle(model, steps: 2)
        #expect(model.pageIndex == 0)
        #expect(model.regionIndex == 1)
        model.stepBackward()
        #expect(model.regionIndex == 0)
        model.stepBackward()
        #expect(model.pageIndex == 0)
        #expect(model.regionIndex == 0)
    }

    @Test func showingAnAnchorOpensTheColumnThatHoldsIt() async throws {
        let model = makeModel()
        let anchor = TextAnchor(quoted: "Page 0 column 1 block 2", before: "", after: "", pageIndex: 0)
        model.show(ReadingPosition(pageIndex: 0, anchor: anchor, mode: .column))
        try await settle(model, steps: 1)
        #expect(model.regionIndex == 1)
        #expect(model.regionText.hasPrefix("Page 0 column 1 block 0"))
    }

    @Test func pageImageDensityFollowsTheNarrowestColumn() {
        let narrow = ColumnRegion(bounds: CGRect(x: 0, y: 0, width: 255, height: 600), firstOrder: 0, lastOrder: 1)
        let wide = ColumnRegion(bounds: CGRect(x: 0, y: 0, width: 510, height: 600), firstOrder: 2, lastOrder: 3)
        #expect(ColumnReadingModel.pixelsPerPoint(for: [wide, narrow]) == 4)
        #expect(ColumnReadingModel.pixelsPerPoint(for: [wide]) == 2)
        #expect(ColumnReadingModel.pixelsPerPoint(for: []) == 3)
        #expect(ColumnReadingModel.pixelsPerPoint(for: [ColumnRegion(bounds: CGRect(x: 0, y: 0, width: 40, height: 10), firstOrder: 0, lastOrder: 0)]) == 6)
    }

    @Test func aSelectionInsideAHeadingIsNotOfferedForHighlighting() {
        let page = PageText(pageIndex: 0, blocks: [
            TextBlock(text: "2. Methods", kind: .heading, bounds: CGRect(x: 40, y: 700, width: 200, height: 20), order: 0),
            TextBlock(text: "We sampled four sites.", kind: .paragraph, bounds: CGRect(x: 40, y: 600, width: 300, height: 60), order: 1)
        ], source: .pdfKit)
        let inHeading = CGRect(x: 60, y: 704, width: 80, height: 12)
        let inParagraph = CGRect(x: 40, y: 640, width: 300, height: 12)
        #expect(!ColumnReadingModel.isHighlightable([inHeading], on: page))
        #expect(ColumnReadingModel.isHighlightable([inParagraph], on: page))
        #expect(ColumnReadingModel.isHighlightable([inHeading, inParagraph], on: page))
    }

    @Test func scrollingInsideAColumnReportsThePlaceReachedAndLandsThereAgain() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: URL(filePath: "/dev/null"), pageCount: 1)
        let log = PositionRecorder()
        let highlights = ReadingHighlights()
        let counter = LandingCounter()
        highlights.mediator.register(counter)
        let events = ReadingEvents(onReferenceMention: { _ in }, onPositionChange: { log.add($0) })
        let model = ColumnReadingModel(paper: paper, extractor: LongBlockExtractor(), renderer: PageImageRenderer(), events: events, highlights: highlights)
        model.show(ReadingPosition(pageIndex: 0, anchor: nil, mode: .column))
        try await settle(model, steps: 1)
        #expect(log.positions.last?.anchor?.quoted.hasPrefix("w0 w1") == true)
        model.scrolled(toTop: 400, moved: 300, screen: 700)
        let reached = try #require(log.positions.last?.anchor)
        #expect(reached.quoted.hasPrefix("w65 "))
        #expect(!reached.before.isEmpty)
        #expect(counter.left == 0)
        model.scrolled(toTop: 160, moved: 800, screen: 700)
        #expect(counter.left == 1)
        #expect(log.positions.last?.anchor?.quoted.hasPrefix("lower block") == true)
        model.show(ReadingPosition(pageIndex: 0, anchor: reached, mode: .column))
        let focus = try #require(model.focus)
        #expect(abs(focus.maxY - 400) <= 12)
        #expect(log.positions.last?.anchor == reached)
    }

    private func mark(_ quoted: String, page: Int, paper: PaperID) -> HighlightSnapshot {
        let anchor = TextAnchor(quoted: quoted, before: "", after: "", pageIndex: page)
        return HighlightSnapshot(id: HighlightID(), paperID: paper, anchor: anchor, section: nil, color: .rose, note: nil, dateCreated: .now, dateModified: .now)
    }

    @Test func aMarkIsDrawnOnItsEstimatedLinesOrNotAtAllButNeverAsAWholeBlock() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: URL(filePath: "/dev/null"), pageCount: 3)
        let events = ReadingEvents(onReferenceMention: { _ in }, onPositionChange: { _ in })
        let highlights = ReadingHighlights()
        let known = mark("p0w10 p0w11 p0w12", page: 0, paper: paper.id)
        highlights.marks = [known, mark("words the page does not hold", page: 0, paper: paper.id)]
        let model = ColumnReadingModel(paper: paper, extractor: SourcedExtractor(source: .pdfKit), renderer: PageImageRenderer(), events: events, highlights: highlights)
        model.show(ReadingPosition(pageIndex: 0, anchor: nil, mode: .column))
        try await settle(model, steps: 1)
        await model.refreshMarks()
        #expect(model.marks.map(\.id) == [known.id])
        let rect = try #require(model.marks.first?.rects.first)
        #expect(rect.height < 60)
    }

    @Test func recognizedPagesDrawEstimatedLinesAndAPageBreakQuoteShowsOnBothPages() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: URL(filePath: "/dev/null"), pageCount: 3)
        let events = ReadingEvents(onReferenceMention: { _ in }, onPositionChange: { _ in })
        let highlights = ReadingHighlights()
        let inside = mark("p0w10 p0w11 p0w12", page: 0, paper: paper.id)
        let across = mark("p0w58 p0w59 p1w0 p1w1 p1w2", page: 0, paper: paper.id)
        highlights.marks = [inside, across]
        let model = ColumnReadingModel(paper: paper, extractor: SourcedExtractor(source: .vision), renderer: PageImageRenderer(), events: events, highlights: highlights)
        model.show(ReadingPosition(pageIndex: 0, anchor: nil, mode: .column))
        try await settle(model, steps: 1)
        await model.refreshMarks()
        #expect(model.marks.map(\.id) == [inside.id, across.id])
        let first = try #require(model.marks.first?.rects.first)
        #expect(first.height < 60)
        #expect(first.maxY < 440 && first.minY > 320)
        #expect(model.marks.last?.rects.first?.minY == 200)
        #expect(model.marksSummary.contains("Rose highlight: p0w10 p0w11 p0w12"))
        model.show(ReadingPosition(pageIndex: 1, anchor: nil, mode: .column))
        try await settle(model, steps: 2)
        await model.refreshMarks()
        #expect(model.marks.map(\.id) == [across.id])
        #expect(model.marks.first?.rects.first?.maxY == 440)
    }

    @Test func pageThatCannotBeRenderedIsMarkedFailedAndCanStillBeSteppedPast() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: URL(filePath: "/dev/null"), pageCount: 2)
        let events = ReadingEvents(onReferenceMention: { _ in }, onPositionChange: { _ in })
        let extractor = CountingTextExtractor(failure: .documentUnavailable)
        let model = ColumnReadingModel(paper: paper, extractor: extractor, renderer: PageImageRenderer(), events: events)
        model.show(ReadingPosition(pageIndex: 0, anchor: nil, mode: .column))
        try await settle(model, steps: 1)
        #expect(model.pageFailed)
        #expect(model.stepLabel == "Next page")
        model.stepForward()
        try await settle(model, steps: 2)
        #expect(model.pageIndex == 1)
        #expect(model.stepLabel == nil)
    }
}
