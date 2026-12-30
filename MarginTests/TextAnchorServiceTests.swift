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

    @Test func anAnchorInsideAParagraphFindsItsOwnOffsetAgain() throws {
        let words = (0..<60).map { "word\($0)" }
        let text = words.joined(separator: " ")
        let inside = try #require(text.range(of: "word31"))
        let offset = text.distance(from: text.startIndex, to: inside.lowerBound) + 3
        let anchor = service.anchor(at: offset, in: text, pageIndex: 4)
        #expect(anchor.quoted.hasPrefix("word31 word32"))
        #expect(anchor.before.hasSuffix("word30 "))
        #expect(anchor.pageIndex == 4)
        #expect(service.offset(of: anchor, in: text) == offset - 3)
        #expect(service.anchor(at: 0, in: text, pageIndex: 4) == service.anchor(forStartOf: text, pageIndex: 4))
        #expect(service.anchor(at: 4000, in: text, pageIndex: 4) == service.anchor(forStartOf: text, pageIndex: 4))
        let repeated = "the same words again and the same words again and the same words again"
        let second = service.anchor(at: 27, in: repeated, pageIndex: 0, words: 3)
        #expect(service.offset(of: second, in: repeated) == 25)
    }

    @Test func allCapsHeadingsCountAsSections() {
        let caps = TextBlock(text: "2 | MATERIALS AND METHODS", kind: .heading, bounds: .zero, order: 0)
        let mixed = TextBlock(text: "2. Methods", kind: .heading, bounds: .zero, order: 1)
        let bare = TextBlock(text: "2.1", kind: .heading, bounds: .zero, order: 2)
        let body = TextBlock(text: "RESULTS", kind: .paragraph, bounds: .zero, order: 3)
        #expect(TextAnchorService.isSection(caps))
        #expect(TextAnchorService.isSection(mixed))
        #expect(!TextAnchorService.isSection(bare))
        #expect(!TextAnchorService.isSection(body))
        #expect(!TextAnchorService.isSection(TextBlock(text: "OPEN ACCESS", kind: .heading, bounds: .zero, order: 4)))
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

    @Test func aRepeatedWordIsAnchoredAtTheOccurrenceItsContextPointsTo() throws {
        let service = TextAnchorService()
        let text = "The seeds were counted. Later the seeds were weighed twice. Finally the seeds were stored cold."
        let second = try #require(text.range(of: "seeds were weighed")).lowerBound
        let wanted = second..<text.index(second, offsetBy: 5)
        let exact = service.anchor(in: text, selected: wanted, pageIndex: 0)
        #expect(service.range(of: exact, in: text) == wanted)
        let drifted = TextAnchor(quoted: "seeds", before: "counted.  Later the", after: "were weighed  two times", pageIndex: 0)
        #expect(service.range(of: drifted, in: text) == wanted)
        let third = try #require(text.range(of: "seeds were stored")).lowerBound
        let last = TextAnchor(quoted: "seeds", before: "and finally the", after: "were stored warm", pageIndex: 0)
        #expect(service.range(of: last, in: text)?.lowerBound == third)
        let bare = TextAnchor(quoted: "seeds", before: "", after: "", pageIndex: 0)
        #expect(service.range(of: bare, in: text)?.lowerBound == text.range(of: "seeds")?.lowerBound)
    }

    @Test func aColumnSelectionWithPageContextAnchorsTheOccurrencePicked() throws {
        let service = TextAnchorService()
        let page = PageText(pageIndex: 3, blocks: [
            TextBlock(text: "The ringtail ate the fruit of the juniper.", kind: .paragraph, bounds: CGRect(x: 0, y: 300, width: 200, height: 40), order: 0),
            TextBlock(text: "Then the fox ate the fruit of the cactus.", kind: .paragraph, bounds: CGRect(x: 0, y: 200, width: 200, height: 40), order: 1)
        ], source: .pdfKit)
        let anchor = service.anchor(quoting: "fruit", before: "juniper.\nThen the fox ate the", after: "of the\ncactus.", on: page)
        #expect(anchor.quoted == "fruit")
        #expect(anchor.before.contains("Then the fox ate the"))
        #expect(anchor.after.contains("of the cactus"))
        #expect(service.blockIndex(of: anchor, in: page) == 1)
        #expect(service.blockIndex(of: service.anchor(quoting: "fruit", on: page), in: page) == 0)
    }

    @Test func aQuoteAcrossAPageBreakSplitsIntoTheTwoPages() throws {
        let service = TextAnchorService()
        let first = "Earlier words on the page. The seeds dispersed by mammals were"
        let second = "more viable than the control seeds. Later words follow."
        let anchor = TextAnchor(quoted: "dispersed by mammals were more viable than the control", before: "The seeds", after: "seeds.", pageIndex: 4)
        let parts = try #require(service.split(anchor, across: first, and: second))
        #expect(parts.head.quoted == "dispersed by mammals were")
        #expect(parts.head.pageIndex == 4)
        #expect(parts.tail.quoted == "more viable than the control")
        #expect(parts.tail.pageIndex == 5)
        #expect(service.split(anchor, across: first, and: "Nothing that matches.") == nil)
        let inside = TextAnchor(quoted: "seeds dispersed by mammals", before: "", after: "", pageIndex: 4)
        #expect(service.split(inside, across: first, and: second) == nil)
    }

    @Test func estimatedRectsCoverOnlyTheLinesOfEachBlockTheQuoteTouches() throws {
        let service = TextAnchorService()
        let one = (0..<40).map { "a\($0)" }.joined(separator: " ")
        let two = (0..<40).map { "b\($0)" }.joined(separator: " ")
        let page = PageText(pageIndex: 0, blocks: [
            TextBlock(text: one, kind: .paragraph, bounds: CGRect(x: 10, y: 300, width: 200, height: 120), order: 0),
            TextBlock(text: two, kind: .paragraph, bounds: CGRect(x: 10, y: 100, width: 200, height: 120), order: 1)
        ], source: .vision)
        let within = service.estimatedRects(of: TextAnchor(quoted: "a20 a21", before: "", after: "", pageIndex: 0), in: page)
        #expect(within.count == 1)
        #expect(within[0].height <= 24)
        #expect(within[0].midY > 330 && within[0].midY < 390)
        let across = service.estimatedRects(of: TextAnchor(quoted: "a38 a39 b0 b1", before: "", after: "", pageIndex: 0), in: page)
        #expect(across.count == 2)
        #expect(across[0].minY == 300)
        #expect(across[1].maxY == 220)
        #expect(service.estimatedRects(of: TextAnchor(quoted: "absent words", before: "", after: "", pageIndex: 0), in: page).isEmpty)
    }

    @Test func sectionLabelsDropTheBarSeparator() {
        let service = TextAnchorService()
        let page = PageText(pageIndex: 1, blocks: [
            TextBlock(text: "1 | Introduction", kind: .heading, bounds: CGRect(x: 0, y: 700, width: 100, height: 12), order: 0),
            TextBlock(text: "Endozoochory is a seed dispersal process in animals.", kind: .paragraph, bounds: CGRect(x: 0, y: 600, width: 200, height: 60), order: 1)
        ], source: .pdfKit)
        let anchor = TextAnchor(quoted: "seed dispersal", before: "", after: "", pageIndex: 1)
        #expect(service.section(for: anchor, pages: [page]) == "1 Introduction")
        #expect(TextAnchorService.sectionLabel("1 | INTRODUCTION") == "1 INTRODUCTION")
        #expect(TextAnchorService.sectionLabel("2.3 |Identification of seeds") == "2.3 Identification of seeds")
        #expect(TextAnchorService.sectionLabel("3. Results") == "3. Results")
    }

    @Test func aSelectionOutsideTheReadableBlocksKeepsItsWordsAndJoinsBrokenLines() {
        let service = TextAnchorService()
        let page = PageText(pageIndex: 0, blocks: [
            TextBlock(text: "Readable paragraph of the page.", kind: .paragraph, bounds: CGRect(x: 0, y: 300, width: 200, height: 40), order: 0)
        ], source: .pdfKit)
        let anchor = service.anchor(quoting: "Aguascalientes, Mexico\nforest ecosystems can ben-\nefit from carnivores", on: page)
        #expect(anchor.quoted == "Aguascalientes, Mexico forest ecosystems can benefit from carnivores")
        #expect(service.range(of: anchor, in: "x Aguascalientes, Mexico\nforest ecosystems can ben-\nefit from carnivores y") != nil)
    }
}
