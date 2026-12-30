// Checks anchor normalization, resolution order, PDFKit and Vision agreement and the section rule.
import CoreGraphics
import Foundation
import Testing
@testable import Margin

struct TextAnchorServiceTests {
    private let service = TextAnchorService()

    private func page(_ index: Int, _ blocks: [(BlockKind, String)], source: TextSource = .pdfKit) -> PageText {
        PageText(
            pageIndex: index,
            blocks: blocks.enumerated().map { order, entry in
                TextBlock(text: entry.1, kind: entry.0, bounds: CGRect(x: 0, y: 700 - 50 * CGFloat(order), width: 300, height: 40), order: order)
            },
            source: source
        )
    }

    @Test(arguments: [
        ("Kelp  Canopy\n\tLOSS", "kelp canopy loss"),
        ("  leading and trailing  ", "leading and trailing"),
        ("thresh-\nold and well-known", "threshold and well-known"),
        ("thresh- \n  old", "threshold"),
        ("e\u{FB03}cient \u{FB01}eld \u{FB02}ow o\u{FB00}", "efficient field flow off"),
        ("\u{201C}quoted\u{201D} it\u{2019}s 5\u{2013}6", "\"quoted\" it's 5-6"),
        ("soft\u{00AD}hyphen", "softhyphen")
    ])
    func normalizationFollowsDecisionA(raw: String, expected: String) {
        #expect(service.normalize(raw) == expected)
    }

    @Test func resolutionPrefersExactThenQuoteThenPage() {
        let text = page(3, [
            (.heading, "3. Results"),
            (.paragraph, "Urchin density rose sharply. Kelp canopy loss was followed by a threefold rise in urchin density."),
            (.paragraph, "Later, urchin density fell again at two sites.")
        ])
        let exact = TextAnchor(quoted: "urchin density", before: "Later, ", after: " fell again", pageIndex: 3)
        let loose = TextAnchor(quoted: "urchin density", before: "words that are gone ", after: " and more", pageIndex: 3)
        let gone = TextAnchor(quoted: "sea otters returned", before: "", after: "", pageIndex: 3)
        let all = service.normalize(text.blocks.map(\.text).joined(separator: "\n"))
        let second = all.ranges(of: "urchin density").last
        let first = all.ranges(of: "urchin density").first
        func offsets(_ range: Range<String.Index>?) -> Range<Int>? {
            range.map { all.distance(from: all.startIndex, to: $0.lowerBound)..<all.distance(from: all.startIndex, to: $0.upperBound) }
        }
        #expect(service.resolve(exact, in: text) == offsets(second).map(AnchorResolution.exact))
        #expect(service.resolve(loose, in: text) == offsets(first).map(AnchorResolution.quoteOnly))
        #expect(service.resolve(gone, in: text) == .pageOnly)
        #expect(service.resolve(TextAnchor(quoted: " ", before: "", after: "", pageIndex: 3), in: text) == .pageOnly)
    }

    @Test func pdfKitAndVisionTextResolveToTheSameRange() {
        let pdfKit = page(1, [
            (.paragraph, "The e\u{FB03}ciency of the \u{FB01}rst trans-"),
            (.paragraph, "ect was \u{201C}high\u{201D}   in every season.")
        ])
        let vision = page(1, [
            (.paragraph, "The efficiency of the first"),
            (.paragraph, "transect was \"high\" in"),
            (.paragraph, "every season.")
        ], source: .vision)
        let anchor = service.anchor(quoting: "first transect was \u{201C}high\u{201D}", on: pdfKit)
        let fromPDFKit = service.resolve(anchor, in: pdfKit)
        let fromVision = service.resolve(anchor, in: vision)
        guard case .exact(let range) = fromPDFKit else {
            Issue.record("PDFKit text did not resolve exactly: \(fromPDFKit)")
            return
        }
        #expect(fromVision == fromPDFKit)
        #expect(String(Array(service.normalize("The efficiency of the first transect was \"high\" in every season."))[range]) == "first transect was \"high\"")
    }

    @Test func sectionIsTheNearestPrecedingHeading() {
        let pages = [
            page(1, [(.heading, "1. Introduction"), (.paragraph, "Kelp forests are productive.")]),
            page(2, [(.paragraph, "They also store carbon in winter."), (.heading, "2. Methods"), (.paragraph, "We surveyed twelve sites."), (.heading, "3. Results"), (.paragraph, "Density rose.")])
        ]
        func anchor(_ quote: String, _ index: Int) -> TextAnchor {
            TextAnchor(quoted: quote, before: "", after: "", pageIndex: index)
        }
        #expect(service.section(for: anchor("surveyed twelve sites", 2), pages: pages) == "2. Methods")
        #expect(service.section(for: anchor("store carbon", 2), pages: pages) == "1. Introduction")
        #expect(service.section(for: anchor("Density rose", 2), pages: pages) == "3. Results")
        #expect(service.section(for: anchor("text that is not there", 2), pages: pages) == "1. Introduction")
        #expect(service.section(for: anchor("Kelp forests", 1), pages: [page(1, [(.paragraph, "Kelp forests are productive.")])]) == nil)
        #expect(service.section(for: anchor("Kelp forests", 1), pages: [page(1, [(.heading, "ORIGINAL RESEARCH"), (.paragraph, "Kelp forests are productive.")])]) == nil)
    }

    @Test func anchorsCarryTenWordsOfContextAndFindTheirTextAgain() throws {
        let text = "one two three four five six seven eight nine ten eleven KELP canopy twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty twentyone twentytwo"
        let selected = try #require(text.range(of: "KELP canopy"))
        let anchor = service.anchor(in: text, selected: selected, pageIndex: 4)
        #expect(anchor.quoted == "KELP canopy")
        #expect(anchor.before == "two three four five six seven eight nine ten eleven ")
        #expect(anchor.after == " twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty twentyone")
        #expect(anchor.pageIndex == 4)
        let found = try #require(service.find(anchor, in: "Earlier words. " + text))
        #expect(found.exact)
        #expect(("Earlier words. " + text)[found.range] == "KELP canopy")
        let moved = try #require(service.find(anchor, in: "kelp   canopy in other words"))
        #expect(!moved.exact)
        #expect(service.find(anchor, in: "nothing alike") == nil)
        let start = service.anchor(forStartOf: text, pageIndex: 0)
        #expect(start.quoted == "one two three four five six seven eight nine ten")
        #expect(service.matches(start, text: text))
    }

    @Test func anchorMadeFromPageTextMatchesTheReflowedParagraph() throws {
        let extracted = page(2, [(.paragraph, "The barrens persisted through the 2021 sur-"), (.paragraph, "vey at every northern site.")])
        let reflowed = "The barrens persisted through the 2021 survey at every northern site."
        let anchor = service.anchor(quoting: "the 2021 sur-\nvey at every", on: extracted)
        #expect(anchor.quoted == "the 2021 survey at every")
        let found = try #require(service.find(anchor, in: reflowed))
        #expect(found.exact)
        #expect(reflowed[found.range] == "the 2021 survey at every")
        #expect(service.resolve(anchor, in: extracted) != .pageOnly)
    }
}
