// Checks that the extraction chain routes pages by text layer and orders two-column blocks.
import CoreGraphics
import Foundation
import PDFKit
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

        let kept = try await handler.extract(page: 1, of: textDocument)
        #expect(kept.source == .pdfKit)
        #expect(await successor.log.pages.isEmpty)

        for page in 0..<5 {
            let passed = try await handler.extract(page: page, of: scannedDocument)
            #expect(passed.source == .vision)
        }
        #expect(await successor.log.pages == [0, 1, 2, 3, 4])
    }

    @Test func aCropBoxWithAnOffsetOriginKeepsFiguresWhereTheTextIs() async throws {
        let source = Fixture.url("01-two-column-ecology")
        let original = try await TextExtractionChain.make().extract(page: 2, of: DocumentHandle(paperID: PaperID(), fileURL: source))
        let pdf = try #require(PDFDocument(url: source))
        let page = try #require(pdf.page(at: 2))
        let media = page.bounds(for: .mediaBox)
        let shift = CGPoint(x: 30, y: 20)
        page.setBounds(CGRect(x: shift.x, y: shift.y, width: media.width - shift.x, height: media.height - shift.y), for: .cropBox)
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).pdf")
        #expect(pdf.write(to: copy))
        defer { try? FileManager.default.removeItem(at: copy) }
        let cropped = try await TextExtractionChain.make().extract(page: 2, of: DocumentHandle(paperID: PaperID(), fileURL: copy))
        let figure = try #require(original.blocks.first { $0.kind == .figure })
        let moved = try #require(cropped.blocks.first { $0.kind == .figure })
        #expect(abs(moved.bounds.minX - (figure.bounds.minX - shift.x)) <= 5)
        #expect(abs(moved.bounds.minY - (figure.bounds.minY - shift.y)) <= 5)
        #expect(abs(moved.bounds.width - figure.bounds.width) <= 5)
        #expect(abs(moved.bounds.height - figure.bounds.height) <= 5)
    }

    @Test func visionHandlerClaimsOnlyPagesWithoutTextLayer() async throws {
        let successor = RecordingExtractionHandler()
        let handler = VisionExtractionHandler(reader: TextExtractionActor(), next: successor)
        #expect(try await handler.extract(page: 0, of: fixture("05-scanned-medicine")).blocks.isEmpty == false)
        #expect(await successor.log.pages.isEmpty)
        _ = try await handler.extract(page: 1, of: fixture("01-two-column-ecology"))
        #expect(await successor.log.pages == [1])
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
