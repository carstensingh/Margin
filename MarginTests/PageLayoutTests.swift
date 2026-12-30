// Checks reading order, block kinds and figure regions on synthetic page layouts.
import CoreGraphics
import Foundation
import Testing
@testable import Margin

struct PageLayoutTests {
    private let pageSize = CGSize(width: 600, height: 800)

    private func lines(_ prefix: String, x: CGFloat, top: CGFloat, count: Int, width: CGFloat = 230) -> [TextFragment] {
        (0..<count).map { index in
            let text = "\(prefix) line \(index) has several plain words in it"
            return TextFragment(text: text, bounds: CGRect(x: x, y: top - 12 * CGFloat(index), width: width, height: 10), fontSize: 10)
        }
    }

    @Test func columnsAreReadLeftThenRightBelowASpanningTitle() {
        let title = TextFragment(text: "A Title Across Both Columns", bounds: CGRect(x: 50, y: 700, width: 490, height: 18), fontSize: 18)
        let fragments = lines("Right", x: 310, top: 660, count: 8) + [title] + lines("Left", x: 50, top: 660, count: 8)
        let blocks = PageLayoutAnalyzer(sizesAreExact: true).blocks(from: fragments, presets: [], pageSize: pageSize)
        #expect(blocks.map(\.order) == Array(blocks.indices))
        #expect(blocks.first?.kind == .heading)
        #expect(blocks.first?.text == "A Title Across Both Columns")
        let body = blocks.dropFirst().map { String($0.text.prefix(4)) }
        #expect(body == ["Left", "Righ"])
        #expect(blocks.dropFirst().allSatisfy { $0.kind == .paragraph })
        #expect(PageColumns(blocks: blocks).gutters.count == 1)
    }

    @Test func singleColumnPageHasNoGutter() {
        let blocks = PageLayoutAnalyzer(sizesAreExact: true).blocks(from: lines("Only", x: 60, top: 700, count: 20, width: 480), presets: [], pageSize: pageSize)
        #expect(blocks.count == 1)
        #expect(PageColumns(blocks: blocks).gutters.isEmpty)
        #expect(PageColumns(blocks: blocks).column(of: blocks[0].bounds) == 0)
    }

    @Test func runningHeadBesideAPageNumberIsNotBodyText() {
        let head = [
            TextFragment(text: "70", bounds: CGRect(x: 50, y: 740, width: 12, height: 9), fontSize: 9),
            TextFragment(text: "A. B. RAPER", bounds: CGRect(x: 270, y: 740, width: 60, height: 9), fontSize: 9)
        ]
        let fragments = head + lines("Body", x: 50, top: 700, count: 12, width: 490)
        let blocks = PageLayoutAnalyzer(sizesAreExact: false).blocks(from: fragments, presets: [], pageSize: pageSize)
        #expect(blocks.first { $0.text == "A. B. RAPER" }?.kind == .other)
        #expect(blocks.filter { $0.kind != .other }.map(\.kind) == [.paragraph])
    }

    @Test func runningHeadThatEndsWithThePageNumberIsNotBodyText() {
        let head = TextFragment(text: "EXPERIENCES IN THE CONTROL OF TREATMENT 71", bounds: CGRect(x: 80, y: 740, width: 400, height: 9), fontSize: 9)
        let fragments = [head] + lines("Body", x: 50, top: 700, count: 12, width: 490)
        let blocks = PageLayoutAnalyzer(sizesAreExact: false).blocks(from: fragments, presets: [], pageSize: pageSize)
        #expect(blocks.first { $0.text.hasPrefix("EXPERIENCES") }?.kind == .other)
    }

    @Test func sectionHeadingLowerOnThePageStaysAHeading() {
        let heading = TextFragment(text: "METHODS", bounds: CGRect(x: 50, y: 560, width: 60, height: 10), fontSize: 10)
        let fragments = lines("Above", x: 50, top: 700, count: 8, width: 490) + [heading] + lines("Below", x: 50, top: 540, count: 8, width: 490)
        let blocks = PageLayoutAnalyzer(sizesAreExact: true).blocks(from: fragments, presets: [], pageSize: pageSize)
        #expect(blocks.map(\.kind) == [.paragraph, .heading, .paragraph])
    }

    @Test(arguments: [
        ("Fig. 3. Results of the experiment", ReferenceKind.figure), ("FIGURE 2", .figure), ("F I G U R E 2 Image of a seed", .figure),
        ("Table 1 Data for each forest", .table), ("TABLE I", .table)
    ])
    func captionLabelsAreRecognized(text: String, kind: ReferenceKind) {
        #expect(CaptionLabel.kind(of: text) == kind)
    }

    @Test(arguments: ["Figure 3 shows the result of the run", "Tables are useful", "The figure 2 above"])
    func proseIsNotACaptionLabel(text: String) {
        #expect(CaptionLabel.kind(of: text) == nil)
    }

    private func ink(dark: CGRect, pageSize: CGSize) -> InkMap {
        let width = Int(pageSize.width)
        let height = Int(pageSize.height)
        var gray = [UInt8](repeating: 255, count: width * height)
        for y in Int(dark.minY)..<Int(dark.maxY) {
            for x in Int(dark.minX)..<Int(dark.maxX) {
                gray[(height - 1 - y) * width + x] = 20
            }
        }
        return InkMap(gray: gray, width: width, height: height, scale: 1)
    }

    @Test func figureAboveItsCaptionBecomesAFigureBlockAndItsLabelsGo() {
        let size = CGSize(width: 200, height: 300)
        let prose = String(repeating: "plain words in a paragraph ", count: 4)
        let blocks = [
            TextBlock(text: prose, kind: .paragraph, bounds: CGRect(x: 30, y: 262, width: 140, height: 30), order: 0),
            TextBlock(text: "Time", kind: .paragraph, bounds: CGRect(x: 80, y: 200, width: 20, height: 8), order: 1),
            TextBlock(text: "Fig. 1. A thing that was measured", kind: .caption, bounds: CGRect(x: 30, y: 130, width: 140, height: 10), order: 2),
            TextBlock(text: prose, kind: .paragraph, bounds: CGRect(x: 30, y: 60, width: 140, height: 50), order: 3)
        ]
        let drawing = CGRect(x: 30, y: 150, width: 140, height: 100)
        let result = FigureRegionDetector().blocks(addingFiguresTo: blocks, ink: ink(dark: drawing, pageSize: size), pageSize: size)
        #expect(result.map(\.kind) == [.paragraph, .figure, .caption, .paragraph])
        #expect(result.map(\.order) == [0, 1, 2, 3])
        let figure = result[1].bounds
        #expect(figure.insetBy(dx: -1, dy: -1).contains(drawing))
        #expect(figure.width <= drawing.width + 12 && figure.height <= drawing.height + 12)
        #expect(!result.contains { $0.text == "Time" })
    }

    @Test func pageWithoutAFigureCaptionIsLeftAlone() {
        let size = CGSize(width: 200, height: 300)
        let blocks = [TextBlock(text: "Table 1 Values", kind: .caption, bounds: CGRect(x: 30, y: 130, width: 140, height: 10), order: 0)]
        let result = FigureRegionDetector().blocks(addingFiguresTo: blocks, ink: ink(dark: CGRect(x: 30, y: 150, width: 140, height: 100), pageSize: size), pageSize: size)
        #expect(result == blocks)
    }

    @Test func captionWithoutInkNearItGetsNoFigure() {
        let size = CGSize(width: 200, height: 300)
        let blocks = [TextBlock(text: "Fig. 1. A thing", kind: .caption, bounds: CGRect(x: 30, y: 30, width: 140, height: 10), order: 0)]
        let result = FigureRegionDetector().blocks(addingFiguresTo: blocks, ink: ink(dark: CGRect(x: 30, y: 200, width: 140, height: 60), pageSize: size), pageSize: size)
        #expect(result == blocks)
    }

    @Test func narrowSidebarInSmallTypeIsReadAfterTheTextBesideIt() {
        let side = (0..<6).map { index in
            TextFragment(text: "Side note \(index) words", bounds: CGRect(x: 50, y: 600 - 40 * CGFloat(index), width: 110, height: 6), fontSize: 6)
        }
        let abstract = lines("Abstract", x: 220, top: 640, count: 20, width: 320)
        let body = lines("Body", x: 220, top: 300, count: 6, width: 320)
        let blocks = PageLayoutAnalyzer(sizesAreExact: true).blocks(from: side + body + abstract, presets: [], pageSize: pageSize)
        let starts = blocks.map { String($0.text.prefix(4)) }
        #expect(starts.first == "Abst")
        #expect(starts.last == "Body")
        #expect(starts.dropFirst().dropLast().allSatisfy { $0 == "Side" })
    }

    @Test func equalColumnsKeepLeftThenRightOrder() {
        let fragments = lines("Right", x: 310, top: 660, count: 12) + lines("Left", x: 50, top: 660, count: 5)
        let blocks = PageLayoutAnalyzer(sizesAreExact: true).blocks(from: fragments, presets: [], pageSize: pageSize)
        #expect(blocks.map { String($0.text.prefix(4)) } == ["Left", "Righ"])
    }

    @Test func symbolFontCodePointsBecomeGreekLettersAndSigns() {
        #expect(SymbolFontText.repaired("\u{F077} and \u{F047}\u{F044}t") == "ω and ΓΔt")
        #expect(SymbolFontText.repaired("\u{F079}(x) \u{F0B5} \u{F061}") == "ψ(x) ∝ α")
        #expect(SymbolFontText.repaired("plain text") == "plain text")
        #expect(!SymbolFontText.hasPrivate(SymbolFontText.repaired("\u{F06B}\u{F074}\u{F059}\u{F071}\u{F06E}\u{F070}\u{F064}\u{F066}\u{F06D}\u{F063}")))
    }

    @Test func textWithAnUnknownPrivateCodePointBecomesACrop() {
        let bounds = CGRect(x: 40, y: 500, width: 300, height: 40)
        let known = TextBlock(text: "rate \u{F047} is fixed", kind: .paragraph, bounds: bounds, order: 0)
        let unknown = TextBlock(text: "rate \u{E123} is fixed", kind: .paragraph, bounds: bounds, order: 1)
        let repaired = SymbolFontText.repaired([known, unknown])
        #expect(repaired[0].kind == .paragraph)
        #expect(repaired[0].text == "rate Γ is fixed")
        #expect(repaired[1].kind == .equation)
    }
}
