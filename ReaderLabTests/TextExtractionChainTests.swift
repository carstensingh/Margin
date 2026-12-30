// Checks that the extraction chain routes pages by text layer and orders two-column blocks.
import CoreGraphics
import Foundation
import Testing
@testable import ReaderLab

struct TextExtractionChainTests {
    private func fixture(_ name: String) -> DocumentHandle {
        Fixture.document(name)
    }

    private func readable(_ page: PageText) -> [TextBlock] {
        page.blocks.filter { $0.kind != .other }
    }

    @Test(arguments: [
        ("01-two-column-ecology", 0), ("01-two-column-ecology", 1), ("01-two-column-ecology", 4),
        ("02-two-column-physics", 2), ("03-two-column-social-science", 5), ("04-single-column-math", 2)
    ])
    func textPagesAreExtractedByPDFKit(name: String, page: Int) async throws {
        let text = try await TextExtractionChain.make().extract(page: page, of: fixture(name))
        #expect(text.source == .pdfKit)
        #expect(text.pageIndex == page)
        #expect(!text.blocks.isEmpty)
        #expect(text.blocks.map(\.order) == Array(text.blocks.indices))
    }

    @Test func pdfKitHandlerKeepsTextPagesAndPassesScannedPagesOn() async throws {
        let successor = RecordingExtractionHandler()
        let handler = PDFKitExtractionHandler(reader: TextExtractionActor(), next: successor)
        let textDocument = fixture("01-two-column-ecology")
        let scannedDocument = fixture("05-scanned-medicine")

        #expect(await handler.canHandle(page: 1, of: textDocument))
        let kept = try await handler.extract(page: 1, of: textDocument)
        #expect(kept.source == .pdfKit)
        #expect(await successor.log.pages.isEmpty)

        for page in 0..<5 {
            #expect(await !handler.canHandle(page: page, of: scannedDocument))
            let passed = try await handler.extract(page: page, of: scannedDocument)
            #expect(passed.source == .vision)
        }
        #expect(await successor.log.pages == [0, 1, 2, 3, 4])
    }

    @Test func visionHandlerClaimsOnlyPagesWithoutTextLayer() async {
        let handler = VisionExtractionHandler(reader: TextExtractionActor(), next: nil)
        #expect(await handler.canHandle(page: 0, of: fixture("05-scanned-medicine")))
        #expect(await !handler.canHandle(page: 1, of: fixture("01-two-column-ecology")))
    }

    @Test func scannedFixturePagesAreRecognizedByVision() async throws {
        let chain = TextExtractionChain.make()
        var captions: [String] = []
        for page in 0..<5 {
            let text = try await chain.extract(page: page, of: fixture("05-scanned-medicine"))
            #expect(text.source == .vision)
            #expect(!text.blocks.isEmpty)
            #expect(text.blocks.allSatisfy { !$0.bounds.isEmpty })
            captions += text.blocks.filter { $0.kind == .caption }.map(\.text)
        }
        #expect(captions.contains { $0.uppercased().hasPrefix("TABLE I") })
    }

    @Test func twoColumnPageOfFixtureOneIsInReadingOrder() async throws {
        let text = try await TextExtractionChain.make().extract(page: 1, of: fixture("01-two-column-ecology"))
        let blocks = readable(text)
        let expectedStarts = [
            "1 |",
            "Endozoochory is a seed dispersal process",
            "Dispersion by endozoochory and diploendozoochory",
            "Passage of the seeds through the digestive tracts",
            "cell walls. Moreover, Costea et al. (2016)",
            "In addition to the viability, change in seed coat",
            "The role of carnivorous mammals as dispersal agents",
            "This study aims to complement and increase"
        ]
        #expect(blocks.count == expectedStarts.count)
        for (block, start) in zip(blocks, expectedStarts) {
            #expect(block.text.hasPrefix(start))
        }
        #expect(blocks.first?.kind == .heading)
        #expect(blocks.dropFirst().allSatisfy { $0.kind == .paragraph })
        #expect(blocks.prefix(4).allSatisfy { $0.bounds.maxX < 298 })
        #expect(blocks.suffix(4).allSatisfy { $0.bounds.minX > 298 })
        #expect(blocks[3].text.hasSuffix("presented testas with damaged"))
        #expect(blocks[1].text.contains("endozoochory process"))
    }

    @Test func headingsFollowColumnOrderWherePDFKitOrderDoesNot() async throws {
        let text = try await TextExtractionChain.make().extract(page: 2, of: fixture("01-two-column-ecology"))
        let headings = text.blocks.filter { $0.kind == .heading }.map(\.text)
        #expect(headings.count == 3)
        #expect(headings.first?.hasPrefix("2 |") == true)
        #expect(headings.dropFirst().first?.hasPrefix("2.1 | Study site") == true)
        #expect(headings.last?.hasPrefix("2.2 | Collection") == true)
        #expect(text.blocks.last?.kind == .caption)
    }

    @Test func tableOnFixtureOnePageFiveIsOneTableBlockAfterItsCaption() async throws {
        let text = try await TextExtractionChain.make().extract(page: 4, of: fixture("01-two-column-ecology"))
        let kinds = text.blocks.map(\.kind)
        let tableIndex = try #require(kinds.firstIndex(of: .table))
        #expect(kinds.filter { $0 == .table }.count == 1)
        #expect(text.blocks[tableIndex - 1].kind == .caption)
        #expect(text.blocks[tableIndex].text.contains("Gray fox"))
    }

    @Test func invalidRequestsThrowTheExactError() async {
        let chain = TextExtractionChain.make()
        await #expect(throws: ExtractionError.pageOutOfRange(99)) {
            try await chain.extract(page: 99, of: fixture("01-two-column-ecology"))
        }
        await #expect(throws: ExtractionError.pageOutOfRange(-1)) {
            try await chain.extract(page: -1, of: fixture("05-scanned-medicine"))
        }
        await #expect(throws: ExtractionError.documentUnavailable) {
            try await chain.extract(page: 0, of: fixture("missing"))
        }
    }

    @Test func visionHandlerAloneRefusesATextPageWithTheExactError() async {
        let handler = VisionExtractionHandler(reader: TextExtractionActor(), next: nil)
        await #expect(throws: ExtractionError.recognitionFailed(1)) {
            try await handler.extract(page: 1, of: fixture("01-two-column-ecology"))
        }
        await #expect(throws: ExtractionError.documentUnavailable) {
            try await handler.extract(page: 0, of: fixture("missing"))
        }
    }

    @Test func visionHandlerPassesATextPageToItsSuccessor() async throws {
        let successor = RecordingExtractionHandler()
        let handler = VisionExtractionHandler(reader: TextExtractionActor(), next: successor)
        _ = try await handler.extract(page: 1, of: fixture("01-two-column-ecology"))
        #expect(await successor.log.pages == [1])
    }

    @Test func columnRegionsOfTwoColumnPageFollowReadingOrder() async throws {
        let text = try await TextExtractionChain.make().extract(page: 1, of: fixture("01-two-column-ecology"))
        let regions = ColumnRegionClustering().regions(for: text, pageSize: CGSize(width: 595, height: 782))
        #expect(regions.count == 2)
        #expect(regions.first.map { $0.bounds.maxX < 298 } == true)
        #expect(regions.last.map { $0.bounds.minX > 298 } == true)
        #expect(regions.first.map(\.lastOrder) ?? 0 < regions.last.map(\.firstOrder) ?? 0)
    }
}
