// Checks column stepping, the step label rule and the page image density of the column model.
import CoreGraphics
import Foundation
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

@MainActor
struct ColumnReadingModelTests {
    private func makeModel(pages: Int = 2) -> ColumnReadingModel {
        let paper = PaperHandle(id: PaperID(), fileURL: URL(filePath: "/dev/null"), pageCount: pages)
        let events = ReadingEvents(onSelection: { _ in }, onReferenceMention: { _ in }, onPositionChange: { _ in })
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
        #expect(model.highlightRects(for: anchor).map(\.rect) == [CGRect(x: 310, y: 200, width: 230, height: 130)])
    }

    @Test func pageImageDensityFollowsTheNarrowestColumn() {
        let narrow = ColumnRegion(bounds: CGRect(x: 0, y: 0, width: 255, height: 600), firstOrder: 0, lastOrder: 1)
        let wide = ColumnRegion(bounds: CGRect(x: 0, y: 0, width: 510, height: 600), firstOrder: 2, lastOrder: 3)
        #expect(ColumnReadingModel.pixelsPerPoint(for: [wide, narrow]) == 4)
        #expect(ColumnReadingModel.pixelsPerPoint(for: [wide]) == 2)
        #expect(ColumnReadingModel.pixelsPerPoint(for: []) == 3)
        #expect(ColumnReadingModel.pixelsPerPoint(for: [ColumnRegion(bounds: CGRect(x: 0, y: 0, width: 40, height: 10), firstOrder: 0, lastOrder: 0)]) == 6)
    }

    @Test func pageThatCannotBeRenderedIsMarkedFailedAndCanStillBeSteppedPast() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: URL(filePath: "/dev/null"), pageCount: 2)
        let events = ReadingEvents(onSelection: { _ in }, onReferenceMention: { _ in }, onPositionChange: { _ in })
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
