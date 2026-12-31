// Checks label matching, the locator chain, the popup resolver and the fixture hit rates.
import CoreGraphics
import Foundation
import PDFKit
import Testing
@testable import Margin

private struct FixedPagesExtractor: TextExtracting {
    var pages: [Int: [TextBlock]]

    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        guard let blocks = pages[page] else { throw ExtractionError.recognitionFailed(page) }
        return PageText(pageIndex: page, blocks: blocks, source: .pdfKit)
    }
}

@MainActor
private final class FigureReports {
    var seen: [[String]] = []
}

struct ReferenceLocatorTests {
    private let document = DocumentHandle(paperID: PaperID(), fileURL: URL(filePath: "/dev/null"))

    private func mention(_ kind: ReferenceKind, _ label: String, page: Int = 0) -> ReferenceMention {
        ReferenceMention(kind: kind, label: label, pageIndex: page)
    }

    private func block(_ kind: BlockKind, _ text: String, _ rect: CGRect, _ order: Int) -> TextBlock {
        TextBlock(text: text, kind: kind, bounds: rect, order: order)
    }

    private var pages: [Int: [TextBlock]] {
        [
            0: [block(.paragraph, "As Figure 2 and Table 1 show, density rose.", CGRect(x: 40, y: 600, width: 300, height: 40), 0)],
            1: [block(.paragraph, "Plain page.", CGRect(x: 40, y: 600, width: 300, height: 40), 0)],
            2: [
                block(.figure, "", CGRect(x: 40, y: 500, width: 300, height: 200), 0),
                block(.caption, "Fig. 1. First drawing.", CGRect(x: 40, y: 480, width: 300, height: 12), 1),
                block(.figure, "", CGRect(x: 40, y: 220, width: 300, height: 200), 2),
                block(.caption, "FIGURE 2 Urchin density at four sites.", CGRect(x: 40, y: 200, width: 300, height: 12), 3)
            ],
            3: [
                block(.caption, "Table 1 Canopy cover by site.", CGRect(x: 40, y: 700, width: 300, height: 12), 0),
                block(.table, "Site Cover", CGRect(x: 40, y: 500, width: 300, height: 190), 1),
                block(.caption, "Figure 12. A caption with no drawing found.", CGRect(x: 40, y: 300, width: 300, height: 12), 2)
            ]
        ]
    }

    private var chain: ReferenceLocatorChain {
        ReferenceLocatorChain.make(extractor: FixedPagesExtractor(pages: pages), pages: StubPageCounter(count: 4))
    }

    @Test(arguments: [
        ("Fig. 2. Density", "Figure 2", true),
        ("FIGURE 2 Density", "Figure 2", true),
        ("F I G U R E 2 Density", "Figure 2", true),
        ("Figure 21. Density", "Figure 2", false),
        ("Figure 2a shows", "Figure 2", true),
        ("TABLE II Doses", "Table II", true),
        ("TABLE III Doses", "Table II", false),
        ("Table 2 Doses", "Figure 2", false)
    ])
    func captionsMatchTheirMention(caption: String, label: String, expected: Bool) {
        let kind: ReferenceKind = label.hasPrefix("Table") ? .table : .figure
        #expect(ReferenceLabel.matches(caption: caption, mention: mention(kind, label)) == expected)
    }

    @Test func figuresBesideTheirCaptionsAreEachPairedWithTheirOwn() async {
        let side: [Int: [TextBlock]] = [0: [
            block(.caption, "Figure 3 Seeds from the scats.", CGRect(x: 44, y: 660, width: 150, height: 78), 0),
            block(.figure, "", CGRect(x: 214, y: 480, width: 340, height: 260), 1),
            block(.figure, "", CGRect(x: 42, y: 304, width: 248, height: 160), 2),
            block(.caption, "Figure 4 Thickness of the testas.", CGRect(x: 44, y: 220, width: 239, height: 79), 3)
        ]]
        let chain = ReferenceLocatorChain.make(extractor: FixedPagesExtractor(pages: side), pages: StubPageCounter(count: 1))
        #expect(await chain.locate(mention(.figure, "Figure 3"), in: document) == .found(kind: .figure, pageIndex: 0, bounds: CGRect(x: 214, y: 480, width: 340, height: 260)))
        #expect(await chain.locate(mention(.figure, "Figure 4"), in: document) == .found(kind: .figure, pageIndex: 0, bounds: CGRect(x: 42, y: 304, width: 248, height: 160)))
    }

    @Test func labelsAreReadFromCaptionsAndEquations() {
        #expect(ReferenceLabel.label(ofCaption: "Fig. 3. Seeds") == "Figure 3")
        #expect(ReferenceLabel.label(ofCaption: "TABLE I Reasons") == "Table I")
        #expect(ReferenceLabel.label(ofCaption: "Seeds of Juniperus") == nil)
        #expect(ReferenceLabel.equationNumber(in: "y = a + b (2.12)") == "2.12")
        #expect(ReferenceLabel.equationNumber(in: "y = a + b") == nil)
        #expect(ReferenceLabel.equationNumber(in: "ZG(H) exp(Jxy) ωD(dσx), (1.1) {x,y}∈E x∈V") == "1.1")
        #expect(ReferenceLabel.equationNumber(in: "(3a) y = f(2) + g(x)") == "3a")
        #expect(ReferenceLabel.equationNumber(in: "y = f(2) + g(x)") == nil)
    }

    @Test func theChainFindsFiguresAndTablesAndFallsBackToAPage() async {
        #expect(await chain.locate(mention(.figure, "Figure 2"), in: document) == .found(kind: .figure, pageIndex: 2, bounds: CGRect(x: 40, y: 220, width: 300, height: 200)))
        #expect(await chain.locate(mention(.figure, "Figure 1"), in: document) == .found(kind: .figure, pageIndex: 2, bounds: CGRect(x: 40, y: 500, width: 300, height: 200)))
        #expect(await chain.locate(mention(.table, "Table 1"), in: document) == .found(kind: .table, pageIndex: 3, bounds: CGRect(x: 40, y: 500, width: 300, height: 190)))
        #expect(await chain.locate(mention(.figure, "Figure 12", page: 1), in: document) == .unknown(pageIndex: 3))
        #expect(await chain.locate(mention(.figure, "Figure 9", page: 1), in: document) == .unknown(pageIndex: 1))
        #expect(CaptionHandler.order(around: 1, count: 4) == [1, 2, 0, 3])
    }

    @Test func theCaptionSearchStopsThreePagesFromTheMention() async {
        var far: [Int: [TextBlock]] = [:]
        for page in 0..<9 { far[page] = [block(.paragraph, "Plain page.", CGRect(x: 40, y: 600, width: 300, height: 40), 0)] }
        far[7] = [
            block(.figure, "", CGRect(x: 40, y: 500, width: 300, height: 200), 0),
            block(.caption, "Fig. 1. A drawing far from the mention.", CGRect(x: 40, y: 480, width: 300, height: 12), 1)
        ]
        let chain = ReferenceLocatorChain.make(extractor: FixedPagesExtractor(pages: far), pages: StubPageCounter(count: 9))
        #expect(await chain.locate(mention(.figure, "Figure 1", page: 4), in: document) == .found(kind: .figure, pageIndex: 7, bounds: CGRect(x: 40, y: 500, width: 300, height: 200)))
        #expect(await chain.locate(mention(.figure, "Figure 1", page: 3), in: document) == .unknown(pageIndex: 3))
    }

    @Test func aCaptionWhoseDrawingSitsOnANearbyPageStillFindsIt() async {
        let rect = CGRect(x: 40, y: 347, width: 338, height: 242)
        let scattered: [Int: [TextBlock]] = [
            0: [block(.paragraph, "See Fig. 1 for doses.", CGRect(x: 40, y: 600, width: 300, height: 20), 0)],
            1: [block(.caption, "Fig. 1.—Distribution of daily dosage.", CGRect(x: 62, y: 336, width: 304, height: 18), 0)],
            2: [block(.paragraph, "Plain page.", CGRect(x: 40, y: 600, width: 300, height: 20), 0)],
            3: [block(.figure, "", rect, 0)]
        ]
        let extractor = FixedPagesExtractor(pages: scattered)
        let chain = ReferenceLocatorChain.make(extractor: extractor, pages: StubPageCounter(count: 4))
        #expect(await chain.locate(mention(.figure, "Figure 1"), in: document) == .found(kind: .figure, pageIndex: 3, bounds: rect))
        let popup = await ReferenceResolver(locator: chain, extractor: extractor).popup(for: mention(.figure, "Figure 1"), in: document)
        #expect(popup.title == "Figure 1 · page 4")
        #expect(popup.caption == "Fig. 1.—Distribution of daily dosage.")
    }

    @Test func popupsCarryTitleCaptionAndAction() async {
        let resolver = ReferenceResolver(locator: chain, extractor: FixedPagesExtractor(pages: pages))
        let figure = await resolver.popup(for: mention(.figure, "Figure 2"), in: document)
        #expect(figure.title == "Figure 2 · page 3")
        #expect(figure.caption == "FIGURE 2 Urchin density at four sites.")
        #expect(figure.action == "Go to figure")
        #expect(figure.kind == .figure)
        let table = await resolver.popup(for: mention(.table, "Table 1"), in: document)
        #expect(table.title == "Table 1 · page 4")
        #expect(table.action == "Go to table")
        let missing = await resolver.popup(for: mention(.figure, "Figure 9", page: 1), in: document)
        #expect(missing.kind == .page)
        #expect(missing.bounds == nil)
        #expect(missing.action == "Go to page 2")
    }

    @Test func theFiguresListFillsAsPagesAreRead() async {
        let extractor = FixedPagesExtractor(pages: pages)
        let chain = ReferenceLocatorChain.make(extractor: extractor, pages: StubPageCounter(count: 4))
        let resolver = ReferenceResolver(locator: chain, extractor: extractor)
        let reports = FigureReports()
        let entries = await resolver.entries(in: PaperHandle(id: PaperID(), fileURL: URL(filePath: "/dev/null"), pageCount: 4)) { found in
            reports.seen.append(found.map(\.label))
        }
        let seen = await reports.seen
        #expect(seen.first == ["Figure 1", "Figure 2"])
        #expect(seen.last == ["Figure 1", "Figure 2", "Table 1"])
        #expect(seen.count == 2)
        #expect(entries.map(\.label) == ["Figure 1", "Figure 2", "Table 1"])
    }

    @Test func theFiguresListHoldsEveryFigureAndTableInPaperOrder() async {
        var scattered = pages
        scattered[1] = [block(.figure, "", CGRect(x: 40, y: 300, width: 200, height: 150), 0), block(.figure, "", CGRect(x: 40, y: 100, width: 200, height: 150), 1)]
        let extractor = FixedPagesExtractor(pages: scattered)
        let chain = ReferenceLocatorChain.make(extractor: extractor, pages: StubPageCounter(count: 4))
        let resolver = ReferenceResolver(locator: chain, extractor: extractor)
        let entries = await resolver.entries(in: PaperHandle(id: PaperID(), fileURL: URL(filePath: "/dev/null"), pageCount: 4))
        #expect(entries.map(\.label) == ["Figure", "Figure", "Figure 1", "Figure 2", "Table 1"])
        #expect(entries.map(\.popup.pageIndex) == [1, 1, 2, 2, 3])
        #expect(entries.map(\.id) == [0, 1, 2, 3, 4])
        guard entries.count == 5 else { return }
        #expect(entries[0].popup.title == "Figure · page 2")
        #expect(entries[0].popup.caption == nil)
        #expect(entries[0].popup.action == "Go to figure")
        #expect(entries[3].popup.bounds == CGRect(x: 40, y: 220, width: 300, height: 200))
        #expect(entries[3].popup.caption == "FIGURE 2 Urchin density at four sites.")
        #expect(entries[4].popup.action == "Go to table")
        #expect(entries.allSatisfy { $0.popup.bounds != nil })
        let empty = ReferenceResolver(locator: chain, extractor: FixedPagesExtractor(pages: [0: []]))
        #expect(await empty.entries(in: PaperHandle(id: PaperID(), fileURL: URL(filePath: "/dev/null"), pageCount: 1)).isEmpty)
    }

    @Test func cropsOpenWithOrWithoutCaptionAndEquationsHaveNoAction() throws {
        let resolver = ReferenceResolver(locator: chain, extractor: FixedPagesExtractor(pages: pages))
        let rect = CGRect(x: 10, y: 10, width: 200, height: 100)
        let bare = try #require(resolver.popup(for: ReadingCrop(kind: .figure, pageIndex: 3, bounds: rect, caption: nil, text: "")))
        #expect(bare.title == "Figure · page 4")
        #expect(bare.caption == nil)
        #expect(bare.action == nil)
        let table = try #require(resolver.popup(for: ReadingCrop(kind: .table, pageIndex: 4, bounds: rect, caption: "TABLE 1 Correlations.", text: "a b")))
        #expect(table.title == "Table 1 · page 5")
        #expect(table.action == nil)
        let numbered = try #require(resolver.popup(for: ReadingCrop(kind: .equation, pageIndex: 3, bounds: rect, caption: nil, text: "y = a + b (1)")))
        #expect(numbered.title == "Equation 1 · page 4")
        #expect(numbered.action == nil)
        #expect(numbered.caption == nil)
        let plain = try #require(resolver.popup(for: ReadingCrop(kind: .equation, pageIndex: 3, bounds: rect, caption: nil, text: "y = a + b")))
        #expect(plain.title == "Equation · page 4")
        #expect(resolver.popup(for: ReadingCrop(kind: .paragraph, pageIndex: 0, bounds: rect, caption: nil, text: "words")) == nil)
    }

    @Test(arguments: ["01-two-column-ecology", "02-two-column-physics", "03-two-column-social-science", "04-single-column-math", "05-scanned-medicine"])
    func hitRateIsRecordedPerFixture(name: String) async throws {
        let bundle = try #require(Bundle(identifier: "com.carstensingh.margin.tests"))
        let url = try #require(bundle.url(forResource: name, withExtension: "pdf", subdirectory: "PDFs"))
        let count = PDFDocument(url: url)?.pageCount ?? 0
        let extractor = TextExtractionChain.make()
        let handle = DocumentHandle(paperID: PaperID(), fileURL: url)
        let locator = ReferenceLocatorChain.make(extractor: extractor, pages: StubPageCounter(count: count))
        var mentions: [String: ReferenceMention] = [:]
        var equations = 0
        for page in 0..<count {
            guard let text = try? await extractor.extract(page: page, of: handle) else { continue }
            for block in text.blocks where block.kind == .paragraph {
                for found in ReferenceMentionDetector().mentions(in: block.text, pageIndex: page) where mentions[found.mention.label] == nil {
                    mentions[found.mention.label] = found.mention
                }
            }
            for block in text.blocks where block.kind == .equation {
                let crop = ReadingCrop(kind: .equation, pageIndex: page, bounds: block.bounds, caption: nil, text: block.text)
                let popup = ReferenceResolver(locator: locator, extractor: extractor).popup(for: crop)
                #expect(popup?.kind == .equation)
                #expect(popup?.action == nil)
                equations += 1
            }
        }
        var hits: [ReferenceKind: (found: Int, total: Int)] = [.figure: (0, 0), .table: (0, 0)]
        var missed: [String] = []
        for mention in mentions.values {
            let location = await locator.locate(mention, in: handle)
            hits[mention.kind]?.total += 1
            if case .found = location {
                hits[mention.kind]?.found += 1
            } else {
                missed.append(mention.label)
            }
        }
        let figures = hits[.figure] ?? (0, 0)
        let tables = hits[.table] ?? (0, 0)
        print("HIT-RATE \(name): figures \(figures.found)/\(figures.total), tables \(tables.found)/\(tables.total), equation crops \(equations), missed \(missed.sorted())")
        #expect(figures.found + tables.found > 0 || figures.total + tables.total == 0)
        let listed = await ReferenceResolver(locator: locator, extractor: extractor).entries(in: PaperHandle(id: handle.paperID, fileURL: url, pageCount: count))
        print("FIGURE-LIST \(name): \(listed.map { "\($0.label) p\($0.popup.pageIndex + 1)" })")
        #expect(Set(listed.compactMap { entry in entry.popup.bounds.map { "\(entry.popup.pageIndex) \($0)" } }).count == listed.filter { $0.popup.bounds != nil }.count, "Two rows of \(name) show the same region")
        #expect(listed.allSatisfy { $0.popup.kind != .page })
        let resolver = ReferenceResolver(locator: locator, extractor: extractor)
        for entry in listed {
            let thumb = await resolver.thumbnail(for: entry.popup, of: url)
            #expect(thumb != nil, "No thumbnail for \(entry.label) of \(name)")
            #expect(max(thumb?.width ?? 0, thumb?.height ?? 0) <= 168)
        }
        #expect(listed.filter { $0.popup.kind == .figure }.count >= figures.found)
        #expect(listed.filter { $0.popup.kind == .table }.count >= tables.found)
    }
}
