// Checks superscript and subscript direction on fixture pages and ToUnicode symbol mapping.
import CoreGraphics
import Foundation
import Testing
@testable import ReaderLab

struct ScriptAndSymbolTests {
    struct Script: Sendable {
        var plain: String
        var at: Int
        var run: String
        var kind: ScriptRunKind

        init(_ plain: String, _ at: Int, _ run: String, _ kind: ScriptRunKind) {
            self.plain = plain
            self.at = at
            self.run = run
            self.kind = kind
        }
    }

    struct DirectionPage: Sendable, CustomTestStringConvertible {
        var fixture: String
        var page: Int
        var scripts: [Script]

        var testDescription: String { "\(fixture) page index \(page)" }
    }

    static let pages: [DirectionPage] = [
        DirectionPage(fixture: "03-two-column-social-science", page: 5, scripts: [
            Script("age, age2, gender", 8, "2", .superscript),
            Script("factori", 6, "i", .subscript),
            Script("EMPSTATi", 7, "i", .subscript),
            Script("Xi", 1, "i", .subscript),
            Script("β0", 1, "0", .subscript)
        ]),
        DirectionPage(fixture: "03-two-column-social-science", page: 6, scripts: [
            Script("sense5", 5, "5", .superscript),
            Script("yi", 1, "i", .subscript),
            Script("β1", 1, "1", .subscript),
            Script("ϵi", 1, "i", .subscript)
        ]),
        DirectionPage(fixture: "03-two-column-social-science", page: 10, scripts: [Script("R2)", 1, "2", .superscript)]),
        DirectionPage(fixture: "04-single-column-math", page: 0, scripts: [
            Script("ZG(h)", 1, "G", .subscript),
            Script("SD-1", 1, "D-1", .superscript),
            Script("e1 = (1,0", 1, "1", .subscript),
            Script("akzk", 1, "k", .subscript),
            Script("akzk", 3, "k", .superscript),
            Script("e-2h", 1, "-2h", .superscript),
            Script("PG", 1, "G", .subscript),
            Script("σx", 1, "x", .subscript)
        ]),
        DirectionPage(fixture: "04-single-column-math", page: 1, scripts: [
            Script("N-1 log ZG(h)", 1, "-1", .superscript),
            Script("N-1 log ZG(h)", 9, "G", .subscript),
            Script("Zd", 1, "d", .superscript),
            Script("r1(Λ,β)", 1, "1", .subscript)
        ]),
        DirectionPage(fixture: "04-single-column-math", page: 2, scripts: [
            Script("Rm", 1, "m", .superscript),
            Script("z1,...,zm", 1, "1", .subscript),
            Script("z1,...,zm", 8, "m", .subscript),
            Script("Symm(R)", 3, "m", .subscript),
            Script("(0,∞)m", 5, "m", .superscript)
        ])
    ]

    private func holds(_ blocks: [TextBlock], _ wanted: Script) -> Bool {
        let plain = Array(wanted.plain)
        return blocks.contains { block in
            let characters = Array(block.text.replacing("−", with: "-"))
            return block.scripts.contains { run in
                let start = run.range.lowerBound - wanted.at
                guard run.kind == wanted.kind, start >= 0, start + plain.count <= characters.count, run.range.upperBound <= characters.count else { return false }
                return String(characters[run.range]) == wanted.run && Array(characters[start..<(start + plain.count)]) == plain
            }
        }
    }

    @Test(arguments: pages)
    func scriptsKeepTheirDirection(_ expected: DirectionPage) async throws {
        let text = try await TextExtractionChain.make().extract(page: expected.page, of: Fixture.document(expected.fixture))
        for mark in [ScriptText.raiseMark, ScriptText.lowerMark, ScriptText.endMark] {
            #expect(!text.blocks.contains { $0.text.contains(mark) })
        }
        for wanted in expected.scripts {
            #expect(holds(text.blocks, wanted), "missing \(wanted.kind) \(wanted.run) in \(wanted.plain)")
            var opposite = wanted
            opposite.kind = wanted.kind == .superscript ? .subscript : .superscript
            #expect(!holds(text.blocks, opposite), "wrong direction for \(wanted.run) in \(wanted.plain)")
        }
    }

    @Test func runsWithoutAUnicodeFormBecomeScriptRunsAndTheTextStaysPlain() async throws {
        let text = try await TextExtractionChain.make().extract(page: 0, of: Fixture.document("04-single-column-math"))
        let block = try #require(text.blocks.first { $0.text.contains("write ZG(h)") })
        #expect(!block.text.contains("Z_G"))
        let characters = Array(block.text)
        let lowered = block.scripts.filter { $0.kind == .subscript }.map { String(characters[$0.range]) }
        #expect(lowered.contains("G"))
        let marked = ScriptText.styled("G", as: .lowered)
        let resolved = ScriptText.resolved([TextBlock(text: "write Z\(marked)(h) and z\(ScriptText.styled("⊤", as: .raised))", kind: .paragraph, bounds: .zero, order: 0)])
        #expect(resolved.first?.text == "write ZG(h) and z⊤")
        #expect(resolved.first?.scripts == [ScriptRun(range: 7..<8, kind: .subscript), ScriptRun(range: 17..<18, kind: .superscript)])
    }

    @Test func privateUseSymbolsOfFixtureTwoAreAllMapped() async throws {
        let handle = Fixture.document("02-two-column-physics")
        let chain = TextExtractionChain.make()
        var joined = ""
        for page in 0..<9 {
            joined += try await chain.extract(page: page, of: handle).blocks.map(\.text).joined(separator: " ")
        }
        #expect(!SymbolFontText.hasPrivate(joined))
        for symbol in ["ω", "δ", "π"] { #expect(joined.contains(symbol)) }
    }

    private func run(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat, size: CGFloat) -> GlyphRun {
        GlyphRun(text: text, codes: text.unicodeScalars.map { Int($0.value) }, start: CGPoint(x: x, y: y), endX: x + width, size: size, font: 0)
    }

    @Test func raisedSmallRunIsSuperscriptAndLoweredIsSubscript() {
        let glyphs = PageGlyphs(
            runs: [
                run("age, age", x: 100, y: 214.51, width: 40, size: 9),
                run("2", x: 140, y: 217.78, width: 3.3, size: 6.84),
                run(", gender", x: 143.8, y: 214.51, width: 30, size: 9),
                run("Z", x: 100, y: 178.07, width: 7.4, size: 10.91),
                run("G", x: 107.4, y: 176.38, width: 6.6, size: 7.97),
                run("(h)", x: 114.5, y: 178.07, width: 15, size: 10.91)
            ],
            fonts: [PDFFontProgram()]
        )
        #expect(ScriptText.kinds(of: glyphs) == [.base, .raised, .base, .base, .lowered, .base])
    }

    @Test func numeratorAboveAFractionBarStaysOnTheBaseline() {
        var glyphs = PageGlyphs(
            runs: [run("x =", x: 100, y: 200, width: 14, size: 10), run("1", x: 115, y: 203.9, width: 4, size: 7)],
            fonts: [PDFFontProgram()]
        )
        #expect(ScriptText.kinds(of: glyphs) == [.base, .raised])
        glyphs.bars = [CGRect(x: 114, y: 202.3, width: 6, height: 0.4)]
        #expect(ScriptText.kinds(of: glyphs) == [.base, .base])
    }

    @Test func fragmentTextIsRewrittenOnlyWhereTheRunsMatch() {
        let stream: [(String, ScriptKind)] = [("age,age", .base), ("2", .raised), (",gender", .base)]
        #expect(ScriptText.rewritten("age, age2, gender", stream: stream) == "age, age\u{FFF9}2\u{FFFB}, gender")
        let block = TextBlock(text: ScriptText.rewritten("age, age2, gender", stream: stream), kind: .paragraph, bounds: .zero, order: 0)
        #expect(ScriptText.resolved([block]).first?.text == "age, age2, gender")
        #expect(ScriptText.resolved([block]).first?.scripts == [ScriptRun(range: 8..<9, kind: .superscript)])
        #expect(ScriptText.rewritten("a anc (t", stream: [("anc", .lowered), ("(t", .base)]) == "a anc (t")
        #expect(ScriptText.unicodeForm("G", as: .lowered) == nil)
        #expect(ScriptText.styled("x∈V", as: .lowered) == "\u{FFFA}x∈V\u{FFFB}")
        #expect(ScriptText.styled("D−1", as: .raised) == "\u{FFF9}D−1\u{FFFB}")
        #expect(ScriptText.styled("∗", as: .raised) == "∗")
    }

    @Test func toUnicodeMapReadsCharactersRangesAndArrays() {
        let cmap = """
        /CIDInit /ProcSet findresource begin 12 dict begin begincmap
        1 begincodespacerange <00> <FF> endcodespacerange
        2 beginbfchar
        <77> <03C9>
        <01> <D835DC9C>
        endbfchar
        2 beginbfrange
        <41> <43> <0391>
        <50> <51> [<03C0> <00660069>]
        endbfrange
        endcmap
        """
        let map = PDFFontProgram.unicodeMap(cmap: Array(cmap.utf8))
        #expect(map[0x77] == "\u{03C9}")
        #expect(map[0x01] == "\u{1D49C}")
        #expect(map[0x41] == "\u{0391}")
        #expect(map[0x43] == "\u{0393}")
        #expect(map[0x50] == "\u{03C0}")
        #expect(map[0x51] == "fi")
        #expect(map[0x00] == nil)
    }

    @Test func symbolMapUsesToUnicodeFirstThenTheSymbolTable() throws {
        var mapped = PDFFontProgram()
        mapped.unicode = [0x77: "\u{03C9}", 0x64: "\u{F064}"]
        mapped.hasToUnicode = true
        let bare = PDFFontProgram()
        let glyphs = PageGlyphs(
            runs: [
                GlyphRun(text: "", codes: [0x77, 0x64], start: .zero, endX: 0, size: 9, font: 0),
                GlyphRun(text: "", codes: [0x70, 0xFE], start: .zero, endX: 0, size: 9, font: 1)
            ],
            fonts: [mapped, bare]
        )
        let symbols = SymbolFontText.pageMap(glyphs)
        let omega = try #require(Unicode.Scalar(UInt32(0xF077)))
        #expect(symbols[omega] == "\u{03C9}")
        #expect(SymbolFontText.repaired("\u{F077}\u{F064}\u{F070}", symbols: symbols) == "\u{03C9}\u{03B4}\u{03C0}")
        let blocks = SymbolFontText.repaired([TextBlock(text: "x \u{F0FE} y", kind: .paragraph, bounds: .zero, order: 0)], symbols: symbols)
        #expect(blocks[0].kind == .equation)
        #expect(blocks[0].text == "x \u{F0FE} y")
    }
}
