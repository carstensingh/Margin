// Checks crop memory bounds, figure items and page image size of the reading models on fixtures.
import CoreGraphics
import Foundation
import Testing
@testable import ReaderLab

private struct FailingExtractor: TextExtracting {
    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        throw ExtractionError.recognitionFailed(page)
    }
}

@MainActor
struct ReadingModelFixtureTests {
    private let silent = ReadingEvents(onSelection: { _ in }, onReferenceMention: { _ in }, onPositionChange: { _ in })

    @Test func offScreenCropsAreEvictedDownToTheLimit() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: Fixture.url("04-single-column-math"), pageCount: 19)
        let model = ReflowedReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, cropLimit: 4)
        for page in 0..<4 {
            await model.load(page: page)
        }
        let equations = (0..<4).flatMap { model.items[$0] ?? [] }.filter { $0.kind == .equation }
        try #require(equations.count > 6)
        for item in equations {
            await model.cropAppeared(item)
        }
        #expect(model.crops.count == equations.count)
        for item in equations.dropLast(2) {
            model.cropDisappeared(item.id)
        }
        #expect(model.crops.count == 6)
        #expect(equations.suffix(2).allSatisfy { model.crops[$0.id] != nil })
        await model.cropAppeared(equations[0])
        #expect(model.crops[equations[0].id] != nil)
    }

    @Test func figureAndItsCaptionBecomeOneReflowedItem() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: Fixture.url("02-two-column-physics"), pageCount: 9)
        let model = ReflowedReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent)
        await model.load(page: 1)
        let items = model.items[1] ?? []
        let figure = try #require(items.first { $0.kind == .figure })
        #expect(figure.caption?.hasPrefix("Fig. 1.") == true)
        #expect(!items.contains { $0.kind == .caption })
        await model.cropAppeared(figure)
        let crop = try #require(model.crops[figure.id])
        #expect(crop.width >= 2 * Int(figure.bounds.width))
    }

    @Test func columnPageImageIsNoLargerThanTheColumnNeeds() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: Fixture.url("01-two-column-ecology"), pageCount: 14)
        let model = ColumnReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent)
        model.show(ReadingPosition(pageIndex: 1, anchor: nil, mode: .column))
        for _ in 0..<600 where model.pageImage == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        let image = try #require(model.pageImage)
        #expect(model.regions.count == 2)
        #expect(image.bytesPerRow * image.height < 32 * 1_048_576)
        #expect(CGFloat(image.width) >= 3 * 340 * model.pageSize.width / (model.regions.map(\.bounds.width).min() ?? 1) - 4)
    }

    @Test func pageThatCannotBeExtractedIsShownAsAPageImageInTheFlow() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: Fixture.url("05-scanned-medicine"), pageCount: 5)
        let model = ReflowedReadingModel(paper: paper, extractor: FailingExtractor(), renderer: PageImageRenderer(), events: silent)
        await model.load(page: 4)
        let item = try #require(model.items[4]?.first)
        #expect(item.isPage)
        #expect(item.text == "Page 5")
        #expect(item.bounds.width > 300 && item.bounds.height > item.bounds.width)
        await model.cropAppeared(item)
        #expect(model.crops[item.id] != nil)
        #expect(model.unshown.isEmpty)
    }

    @Test func columnViewShowsThePageWholeWhenItsTextCannotBeExtracted() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: Fixture.url("05-scanned-medicine"), pageCount: 5)
        let model = ColumnReadingModel(paper: paper, extractor: FailingExtractor(), renderer: PageImageRenderer(), events: silent)
        model.show(ReadingPosition(pageIndex: 4, anchor: nil, mode: .column))
        for _ in 0..<400 where model.stepCount < 1 {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!model.pageFailed)
        #expect(model.pageImage != nil)
        #expect(model.regions.count == 1)
    }
}
