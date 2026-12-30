// Checks block kinds, tables, footnotes, figures and running heads extracted from the fixture PDFs.
import CoreGraphics
import Foundation
import Testing
@testable import ReaderLab

struct FixtureLayoutTests {
    private func page(_ index: Int, of name: String) async throws -> PageText {
        try await TextExtractionChain.make().extract(page: index, of: Fixture.document(name))
    }

    @Test(arguments: [("02-two-column-physics", 9), ("04-single-column-math", 19)])
    func papersWithoutTablesHaveNoTableBlocks(name: String, pages: Int) async throws {
        for index in 0..<pages {
            let text = try await page(index, of: name)
            #expect(!text.blocks.contains { $0.kind == .table }, "table block on page \(index)")
        }
    }

    @Test(arguments: [("01-two-column-ecology", 14, 6), ("02-two-column-physics", 9, 5), ("03-two-column-social-science", 17, 5), ("04-single-column-math", 19, 0)])
    func everyFigureCaptionGetsOneFigureBlockNextToIt(name: String, pages: Int, figures: Int) async throws {
        var count = 0
        for index in 0..<pages {
            let blocks = try await page(index, of: name).blocks
            for (position, block) in blocks.enumerated() where block.kind == .figure {
                count += 1
                #expect(block.bounds.width >= 40 && block.bounds.height >= 30)
                let neighbours = [position - 1, position + 1].filter(blocks.indices.contains).map { blocks[$0] }
                #expect(neighbours.contains { $0.kind == .caption && CaptionLabel.kind(of: $0.text) == .figure }, "figure without caption on page \(index)")
                #expect(!blocks.contains { $0.kind != .figure && block.bounds.contains(CGPoint(x: $0.bounds.midX, y: $0.bounds.midY)) && $0.text.count < 60 })
            }
        }
        #expect(count == figures)
    }

    @Test func labelsInsideFixtureTwoFiguresAreNotBodyText() async throws {
        let first = try await page(1, of: "02-two-column-physics")
        #expect(!first.blocks.contains { ["Time", "Amplitude", "Q-AWG", "HD", "Processor"].contains($0.text) })
        #expect(first.blocks.filter { $0.kind == .figure }.count == 1)
        #expect(first.blocks.contains { $0.kind == .caption && $0.text.hasPrefix("Fig. 1.") })
    }

    @Test func fullWidthTableOfFixtureThreeIsOneTableAfterBothColumns() async throws {
        let blocks = try await page(4, of: "03-two-column-social-science").blocks
        let tableIndex = try #require(blocks.firstIndex { $0.kind == .table })
        #expect(blocks.filter { $0.kind == .table }.count == 1)
        #expect(blocks[tableIndex].bounds.width > 400)
        #expect(blocks[tableIndex].text.contains("0.504***"))
        #expect(blocks[tableIndex - 1].text.hasPrefix("TABLE 1"))
        #expect(blocks[tableIndex - 2].text.hasPrefix("For each of the two items above"))
        #expect(!blocks.contains { $0.kind == .paragraph && $0.text.hasPrefix("LAMB Factor") })
    }

    @Test func footnoteAboveTheTableIsAFootnoteAndTheSentenceAroundItIsAdjacent() async throws {
        let blocks = try await page(4, of: "03-two-column-social-science").blocks
        let note = try #require(blocks.firstIndex { $0.text.hasPrefix("3 Confirmatory") })
        #expect(blocks[note].kind == .footnote)
        #expect(blocks[note - 1].text.hasSuffix("we broaden"))
        #expect(blocks[note + 1].text.hasPrefix("the focus to address"))
    }

    @Test func fixtureThreeKeepsItsEquationsHeadingsAndFootnotes() async throws {
        let blocks = try await page(5, of: "03-two-column-social-science").blocks
        #expect(blocks.contains { $0.kind == .equation && $0.text.hasSuffix("(1)") })
        #expect(blocks.filter { $0.kind == .heading }.map(\.text) == ["Regressors", "Employment status", "Analytical strategy"])
        #expect(blocks.contains { $0.kind == .footnote && $0.text.hasPrefix("4 Note") })
        #expect(blocks.filter { $0.kind == .table }.count == 1)
        #expect(PageColumns(blocks: blocks).gutters.count == 1)
    }

    @Test func fixtureFourIsOneColumnWithNumberedEquations() async throws {
        let blocks = try await page(1, of: "04-single-column-math").blocks
        #expect(PageColumns(blocks: blocks).gutters.isEmpty)
        #expect(blocks.contains { $0.kind == .heading && $0.text == "1.2 Main result" })
        #expect(blocks.filter { $0.kind == .equation }.compactMap { $0.text.split(separator: " ").last }.suffix(2) == ["(1.4)", "(1.5)"])
        let tops = blocks.filter { $0.kind != .other }.map(\.bounds.maxY)
        #expect(tops == tops.sorted(by: >))
    }

    @Test func fixtureTwoEquationPagesSplitIntoTwoColumnRegions() async throws {
        for index in [1, 3, 5, 7] {
            let text = try await page(index, of: "02-two-column-physics")
            let regions = ColumnRegionClustering().regions(for: text, pageSize: CGSize(width: 594, height: 756))
            #expect(regions.count == 2, "page \(index)")
            #expect(regions.first.map { $0.bounds.maxX < 297 } == true)
            #expect(regions.last.map { $0.bounds.minX > 297 } == true)
        }
    }

    @Test func scannedRunningHeadsAreNotBodyText() async throws {
        for index in 1..<5 {
            let blocks = try await page(index, of: "05-scanned-medicine").blocks
            let heads = blocks.filter { $0.text.hasPrefix("A. B. RAPER") || $0.text.hasPrefix("EXPERIENCES IN THE CONTROL") }
            #expect(!heads.isEmpty, "no running head found on page \(index)")
            #expect(heads.allSatisfy { $0.kind == .other }, "running head shown on page \(index)")
        }
    }

    @Test func scannedFigureCaptionBelowATableDoesNotClaimTheTable() async throws {
        let blocks = try await page(1, of: "05-scanned-medicine").blocks
        #expect(blocks.contains { $0.kind == .caption && $0.text.hasPrefix("Fig. 1") })
        #expect(blocks.filter { $0.kind == .table }.count == 1)
        #expect(!blocks.contains { $0.kind == .figure })
    }

    @Test func noPrivateUseCodePointsRemainInTheEquationPaper() async throws {
        let chain = TextExtractionChain.make()
        var text = ""
        for page in 0..<9 {
            text += try await chain.extract(page: page, of: Fixture.document("02-two-column-physics")).blocks.map(\.text).joined(separator: " ")
        }
        #expect(!text.unicodeScalars.contains { (0xE000...0xF8FF).contains($0.value) })
        #expect(text.contains("ψ(x)"))
        #expect(text.contains("Γ"))
        #expect(text.contains("ω"))
    }

    @Test func frontPageSidebarFollowsTitleAndAbstract() async throws {
        let page = try await TextExtractionChain.make().extract(page: 0, of: Fixture.document("03-two-column-social-science"))
        let blocks = page.blocks.sorted { $0.order < $1.order }
        func order(_ start: String) throws -> Int {
            try #require(blocks.first { $0.text.hasPrefix(start) }?.order, "Missing block \(start)")
        }
        let title = try order("Heterogeneities in the latent functions")
        let abstract = try order("Building on social psychologist")
        let openAccess = try order("OPEN ACCESS")
        let edited = try order("EDITED BY")
        let copyright = try order("© 2022")
        let introduction = try order("Introduction")
        #expect(title < abstract)
        #expect(abstract < openAccess)
        #expect(openAccess < edited)
        #expect(copyright < introduction)
    }

    @Test func frontPageAffiliationsFollowTheAbstract() async throws {
        let page = try await TextExtractionChain.make().extract(page: 0, of: Fixture.document("01-two-column-ecology"))
        let blocks = page.blocks.sorted { $0.order < $1.order }
        let abstract = try #require(blocks.first { $0.text.hasPrefix("The seed dispersal mechanisms") }?.order)
        let affiliation = try #require(blocks.first { $0.text.hasPrefix("1Centro de Ciencias") }?.order)
        let keywords = try #require(blocks.first { $0.text.contains("scanning electron microscopy") && $0.order > abstract }?.order)
        #expect(abstract < affiliation)
        #expect(affiliation < keywords)
    }
}
