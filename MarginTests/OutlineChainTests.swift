// Tests for the outline chain: the PDF outline first, then extracted headings, on scripted pages and fixtures.
import CoreGraphics
import Foundation
import Testing
@testable import Margin

actor ScriptedPagesExtractor: TextExtracting {
    private let pages: [Int: [TextBlock]]
    private(set) var requestedPages: [Int] = []

    init(pages: [Int: [(String, BlockKind)]]) {
        self.pages = pages.mapValues { blocks in
            blocks.enumerated().map { order, block in
                TextBlock(text: block.0, kind: block.1, bounds: CGRect(x: 0, y: order * 30, width: 300, height: 20), order: order)
            }
        }
    }

    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        requestedPages.append(page)
        guard let blocks = pages[page] else { throw ExtractionError.pageOutOfRange(page) }
        return PageText(pageIndex: page, blocks: blocks, source: .pdfKit)
    }
}

struct OutlineChainTests {
    private func fixture(_ name: String) throws -> DocumentHandle {
        let bundle = try #require(Bundle(identifier: "com.carstensingh.margin.tests"))
        let url = try #require(bundle.url(forResource: name, withExtension: "pdf", subdirectory: "PDFs"))
        return DocumentHandle(paperID: PaperID(), fileURL: url)
    }

    @Test func thePDFOutlineGivesTheSectionsWithoutThePaperTitle() async throws {
        let handler = PDFOutlineHandler(extractor: nil, next: nil)

        let entries = await handler.outline(for: try fixture("03-two-column-social-science"))

        let sections = entries.filter { $0.level == 0 }
        #expect(sections.map(\.title).prefix(5) == [
            "Introduction", "Methods", "Results", "Discussion and implications", "Data availability statement"
        ])
        #expect(sections.last?.title == "References")
        #expect(sections.count == 12)
        #expect(sections.map(\.pageIndex).prefix(5) == [0, 3, 6, 11, 13])
        #expect(entries.count == 28)
        #expect(entries.prefix(5).map(\.title) == ["Introduction", "Methods", "Data", "Analysis sample", "Measures"])
        #expect(entries.prefix(5).map(\.level) == [0, 0, 1, 1, 1])
        #expect(entries.allSatisfy { $0.level <= 1 })
        #expect(entries.map(\.id) == Array(0..<28))
    }

    @Test func outlineEntriesAreAnchoredToTheirHeadingBlocks() async throws {
        let extractor = ScriptedPagesExtractor(pages: [
            0: [("Heterogeneities in the latent functions", .heading), ("Introduction", .heading), ("Work is more than income.", .paragraph)],
            3: [("We use Methods from panel research.", .paragraph), ("2 Methods", .heading)]
        ])
        let handler = PDFOutlineHandler(extractor: extractor, next: nil)

        let entries = await handler.outline(for: try fixture("03-two-column-social-science"))

        #expect(entries[0].anchor == TextAnchor(quoted: "Introduction", before: "", after: "", pageIndex: 0))
        #expect(entries[1].anchor == TextAnchor(quoted: "2 Methods", before: "", after: "", pageIndex: 3))
        #expect(entries[2].title == "Data")
        #expect(entries[2].anchor == nil)
    }

    @Test(arguments: ["01-two-column-ecology", "02-two-column-physics", "04-single-column-math", "05-scanned-medicine"])
    func fixturesWithoutAPDFOutlineFallThrough(name: String) async throws {
        let handler = PDFOutlineHandler(extractor: nil, next: nil)
        #expect(await handler.outline(for: try fixture(name)).isEmpty)
    }

    @Test func theDestinationPointPicksBetweenHeadingsAndRescuesATitleThatDoesNotMatch() {
        let page = PageText(pageIndex: 0, blocks: [
            TextBlock(text: "Results", kind: .heading, bounds: CGRect(x: 40, y: 700, width: 120, height: 16), order: 0),
            TextBlock(text: "Seeds were counted.", kind: .paragraph, bounds: CGRect(x: 40, y: 600, width: 300, height: 60), order: 1),
            TextBlock(text: "Results", kind: .heading, bounds: CGRect(x: 40, y: 300, width: 120, height: 16), order: 2),
            TextBlock(text: "4 Closing remarks", kind: .heading, bounds: CGRect(x: 40, y: 150, width: 200, height: 16), order: 3)
        ], source: .pdfKit)
        #expect(OutlineAnchors.block(titled: "Results", in: page)?.order == 0)
        #expect(OutlineAnchors.block(titled: "Results", near: CGPoint(x: 40, y: 320), in: page)?.order == 2)
        #expect(OutlineAnchors.block(titled: "Discussion", near: CGPoint(x: 40, y: 170), in: page)?.order == 3)
        #expect(OutlineAnchors.block(titled: "Discussion", near: CGPoint(x: 40, y: 500), in: page) == nil)
        #expect(OutlineAnchors.block(titled: "Discussion", in: page) == nil)
    }

    @Test func headingsBecomeEntriesWithNumberedSubsectionsNested() async throws {
        let extractor = ScriptedPagesExtractor(pages: [
            0: [("Kelp forest collapse", .heading), ("S. Ling, C. Johnson", .heading), ("Abstract text", .paragraph), ("1. Introduction", .heading)],
            1: [("2. Methods", .heading), ("2.1 Study  sites", .heading), ("Fig. 1", .caption), ("2.2 Surveys", .heading)],
            3: [("A.1 Extra tables", .heading), ("R E F E R E N C E S", .heading), ("x", .heading)]
        ])
        let url = try SamplePDF.write(pages: 4)
        let handler = HeadingOutlineHandler(extractor: extractor, next: nil)

        let entries = await handler.outline(for: DocumentHandle(paperID: PaperID(), fileURL: url))

        #expect(entries.map(\.title) == [
            "1. Introduction", "2. Methods", "2.1 Study sites", "2.2 Surveys", "A.1 Extra tables", "REFERENCES"
        ])
        #expect(entries.map(\.level) == [0, 0, 1, 1, 1, 0])
        #expect(entries.map(\.pageIndex) == [0, 1, 1, 1, 3, 3])
        #expect(entries.map(\.id) == Array(0..<6))
        #expect(entries[2].anchor == TextAnchor(quoted: "2.1 Study  sites", before: "", after: "", pageIndex: 1))
        #expect(await extractor.requestedPages == [0, 1, 2, 3])
    }

    @Test func aPaperWithoutHeadingsGivesAnEmptyOutline() async throws {
        let extractor = ScriptedPagesExtractor(pages: [0: [("Only body text", .paragraph)]])
        let url = try SamplePDF.write(pages: 1)

        let entries = await OutlineChain.make(extractor: extractor).outline(for: DocumentHandle(paperID: PaperID(), fileURL: url))

        #expect(entries.isEmpty)
    }

    @Test(arguments: ["01-two-column-ecology", "02-two-column-physics", "04-single-column-math"])
    func theChainUsesExtractedHeadingsWhenThePDFHasNoOutline(name: String) async throws {
        let entries = await OutlineChain.make(extractor: TextExtractionChain.make()).outline(for: try fixture(name))

        #expect(!entries.isEmpty)
        #expect(HeadingOutlineHandler.startsBody(entries[0].title))
        #expect(entries.allSatisfy { $0.anchor != nil && $0.level <= 1 })
        #expect(entries.map(\.pageIndex) == entries.map(\.pageIndex).sorted())
    }

    @Test func theScannedFixtureGivesItsRecognizedHeadings() async throws {
        let entries = await OutlineChain.make(extractor: TextExtractionChain.make()).outline(for: try fixture("05-scanned-medicine"))
        let sections = [
            "THE CLINIC", "THE PATIENTS", "LABORATORY TESTS AND CONTROL", "DRUGS AND DOSAGE",
            "HAEMORRHAGIC INCIDENTS DURING TREATMENT: DEATHS", "THE VALUE OF THE CLINIC"
        ]

        #expect(entries.map(\.title).filter(sections.contains) == sections)
        #expect(entries.filter { sections.contains($0.title) }.map(\.pageIndex) == [0, 0, 1, 2, 3, 4])
        #expect(entries.allSatisfy { $0.level == 0 && $0.anchor != nil })
        #expect(entries.count <= 12)
    }

    @Test func theChainPrefersThePDFOutline() async throws {
        let extractor = ScriptedPagesExtractor(pages: [0: [("A heading the outline does not list", .heading)]])

        let entries = await OutlineChain.make(extractor: extractor).outline(for: try fixture("03-two-column-social-science"))

        #expect(entries.count == 28)
        #expect(entries.first?.title == "Introduction")
    }

    @Test func theCachedProviderAsksOncePerPaper() async throws {
        let extractor = ScriptedPagesExtractor(pages: [0: [("1. Introduction", .heading)]])
        let url = try SamplePDF.write(pages: 1)
        let document = DocumentHandle(paperID: PaperID(), fileURL: url)
        let cached = CachedOutlineProvider(provider: HeadingOutlineHandler(extractor: extractor, next: nil))

        let first = await cached.outline(for: document)
        let second = await cached.outline(for: document)

        #expect(first == second)
        #expect(first.count == 1)
        #expect(await extractor.requestedPages == [0])
    }
}
