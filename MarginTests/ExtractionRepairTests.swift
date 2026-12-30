// Checks letterspaced capitals, split figure captions, captionless figures and column runs with gaps.
import CoreGraphics
import Foundation
import Testing
@testable import Margin

struct ExtractionRepairTests {
    private func run(_ text: String, x: CGFloat, end: CGFloat) -> GlyphRun {
        GlyphRun(text: text, codes: Array(repeating: 0, count: text.count), start: CGPoint(x: x, y: 100), endX: end, size: 10, font: 0)
    }

    @Test func letterspacedCapitalsAreClosedFromTheGlyphRuns() {
        let geometry = LineGeometry()
        #expect(geometry.closedCapitals("1 | INTRODUC TION", runs: [run("1 | INTRODUC", x: 40, end: 110), run("TION", x: 111, end: 140)], size: 10) == "1 | INTRODUCTION")
        #expect(geometry.closedCapitals("R E FE R E N C E S", runs: [run("REFERENCES", x: 40, end: 100)], size: 10) == "REFERENCES")
        #expect(geometry.closedCapitals("MATERIAL S AND METHODS", runs: [run("MATERIALS", x: 40, end: 90), run("AND METHODS", x: 96, end: 160)], size: 10) == "MATERIALS AND METHODS")
        let spaced = Array("ORIGINAL").enumerated().map { run(String($1), x: 40 + 12 * CGFloat($0), end: 47 + 12 * CGFloat($0)) }
            + Array("RESEARCH").enumerated().map { run(String($1), x: 142 + 12 * CGFloat($0), end: 149 + 12 * CGFloat($0)) }
        #expect(geometry.closedCapitals("ORIGINA L R E S E A R CH", runs: spaced, size: 10) == "ORIGINAL RESEARCH")
        #expect(geometry.closedCapitals("DATA AND CODE", runs: [run("DATA AND CODE", x: 40, end: 120)], size: 10) == nil)
        #expect(geometry.closedCapitals("INTRODUC TION", runs: [run("SOMETHING ELSE", x: 40, end: 120)], size: 10) == nil)
        #expect(geometry.closedCapitals("INTRODUC TION", runs: [], size: 10) == nil)
    }

    @Test func aBareFigureLabelTakesTheParagraphBelowAsItsCaption() {
        let blocks = [
            TextBlock(text: "", kind: .figure, bounds: CGRect(x: 66, y: 488, width: 460, height: 252), order: 0),
            TextBlock(text: "FIGURE 2", kind: .caption, bounds: CGRect(x: 68, y: 476, width: 24, height: 5), order: 1),
            TextBlock(text: "Body text of the right column that is not a caption.", kind: .paragraph, bounds: CGRect(x: 308, y: 300, width: 229, height: 60), order: 2),
            TextBlock(text: "Predicted scores by hours worked x2.", kind: .paragraph, bounds: CGRect(x: 68, y: 448, width: 457, height: 24), order: 3, scripts: [ScriptRun(range: 34..<35, kind: .superscript)])
        ]
        let joined = CaptionLabel.joiningBodies(blocks)
        #expect(joined.map(\.kind) == [.figure, .caption, .paragraph])
        #expect(joined[1].text == "FIGURE 2 Predicted scores by hours worked x2.")
        #expect(joined[1].bounds == CGRect(x: 68, y: 448, width: 457, height: 33))
        #expect(joined[1].scripts == [ScriptRun(range: 43..<44, kind: .superscript)])
        #expect(joined.map(\.order) == [0, 1, 2])
        #expect(CaptionLabel.isBare("FIGURE 2"))
        #expect(CaptionLabel.isBare("Fig. 3."))
        #expect(!CaptionLabel.isBare("Figure 2 Urchins"))
        let whole = [TextBlock(text: "Figure 2 Urchin density.", kind: .caption, bounds: CGRect(x: 68, y: 476, width: 200, height: 10), order: 0), blocks[3]]
        #expect(CaptionLabel.joiningBodies(whole).count == 2)
    }

    private func ink(dark: [CGRect], pageSize: CGSize) -> InkMap {
        let width = Int(pageSize.width)
        let height = Int(pageSize.height)
        var gray = [UInt8](repeating: 255, count: width * height)
        for rect in dark {
            for y in Int(rect.minY)..<Int(rect.maxY) {
                for x in Int(rect.minX)..<Int(rect.maxX) {
                    gray[(height - 1 - y) * width + x] = 20
                }
            }
        }
        return InkMap(gray: gray, width: width, height: height, scale: 1)
    }

    @Test func aLargeDrawingOnAPageWithoutACaptionBecomesAFigure() {
        let size = CGSize(width: 400, height: 600)
        let prose = String(repeating: "plain words in a paragraph ", count: 5)
        let blocks = [
            TextBlock(text: prose, kind: .paragraph, bounds: CGRect(x: 40, y: 480, width: 320, height: 60), order: 0),
            TextBlock(text: "30-", kind: .heading, bounds: CGRect(x: 42, y: 380, width: 16, height: 8), order: 1),
            TextBlock(text: "Daily dose in milligrams", kind: .paragraph, bounds: CGRect(x: 120, y: 268, width: 120, height: 8), order: 2),
            TextBlock(text: prose, kind: .paragraph, bounds: CGRect(x: 40, y: 150, width: 320, height: 60), order: 3)
        ]
        let drawing = CGRect(x: 62, y: 280, width: 260, height: 160)
        let detector = FigureRegionDetector()
        let result = detector.blocks(addingLoneFigureTo: blocks, ink: ink(dark: [drawing], pageSize: size), pageSize: size)
        #expect(result.map(\.kind) == [.paragraph, .figure, .paragraph])
        let figure = result[1]
        #expect(figure.bounds.contains(drawing))
        #expect(figure.bounds.contains(blocks[1].bounds))
        #expect(figure.bounds.contains(blocks[2].bounds))
        #expect(!figure.bounds.intersects(blocks[0].bounds))
        let speck = CGRect(x: 62, y: 280, width: 60, height: 40)
        #expect(detector.blocks(addingLoneFigureTo: blocks, ink: ink(dark: [speck], pageSize: size), pageSize: size) == blocks)
        let two = [drawing, CGRect(x: 62, y: 60, width: 260, height: 110)]
        #expect(detector.blocks(addingLoneFigureTo: Array(blocks.prefix(3)), ink: ink(dark: two, pageSize: size), pageSize: size) == Array(blocks.prefix(3)))
    }

    @Test func columnsStaySeparateWhenAHeadingLeavesBlankRowsInOneColumn() {
        var fragments: [TextFragment] = []
        for row in 0..<10 {
            let y = 163 - 13 * CGFloat(row)
            fragments.append(TextFragment(text: "left column line \(row) with several plain words in it", bounds: CGRect(x: 46, y: y, width: 242, height: 10), fontSize: 10))
            if [0, 1, 2, 7, 8, 9].contains(row) {
                fragments.append(TextFragment(text: "right column line \(row) with several plain words too", bounds: CGRect(x: 307, y: y, width: 242, height: 10), fontSize: 10))
            }
            if row == 5 {
                fragments.append(TextFragment(text: "4 | DISCUSSION", bounds: CGRect(x: 307, y: y, width: 96, height: 13), fontSize: 13))
            }
        }
        let blocks = PageLayoutAnalyzer(sizesAreExact: true).blocks(from: fragments, presets: [], pageSize: CGSize(width: 595, height: 790))
        let heading = blocks.first { $0.text == "4 | DISCUSSION" }
        #expect(heading?.kind == .heading)
        #expect(blocks.allSatisfy { $0.bounds.width < 300 })
        #expect(!blocks.contains { $0.text.contains("left") && $0.text.contains("right") })
    }
}
