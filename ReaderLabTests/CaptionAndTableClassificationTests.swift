// Checks that letter-spaced caption labels are closed up and prose blocks are not classed as tables.
import CoreGraphics
import Foundation
import Testing
@testable import ReaderLab

struct CaptionAndTableClassificationTests {
    private func fixture(_ name: String) -> DocumentHandle {
        Fixture.document(name)
    }

    @Test(arguments: [
        (2, ["Figure 1 Location"]), (4, ["Figure 2 Image", "Table 1 Data"]), (6, ["Table 2 Average"]),
        (7, ["Figure 3 Seeds", "Figure 4 Measurements"]), (8, ["Figure 5 Images", "Figure 6 Images"]), (9, ["Table 3 Average"])
    ])
    func letterSpacedCaptionLabelsAreClosedUp(page: Int, labels: [String]) async throws {
        let text = try await TextExtractionChain.make().extract(page: page, of: fixture("01-two-column-ecology"))
        let captions = text.blocks.filter { $0.kind == .caption }.map(\.text)
        for label in labels {
            #expect(captions.contains { $0.hasPrefix(label) }, "missing caption \(label)")
        }
        #expect(!text.blocks.contains { $0.text.contains("F I G U R E") || $0.text.contains("TA B L E") })
        let classifier = BlockClassifier(sizesAreExact: true)
        for caption in captions {
            #expect(classifier.captionLabel(caption) != nil)
        }
    }

    @Test func closedTableCaptionsStillOwnTheirTable() async throws {
        let text = try await TextExtractionChain.make().extract(page: 4, of: fixture("01-two-column-ecology"))
        let caption = try #require(text.blocks.firstIndex { $0.text.hasPrefix("Table 1 Data") })
        #expect(text.blocks.indices.contains(caption + 1) && text.blocks[caption + 1].kind == .table)
        #expect(text.blocks.filter { $0.kind == .table }.count == 1)
    }

    @Test func captionLabelsAreOnlyRewrittenWhenLetterSpaced() {
        let classifier = BlockClassifier(sizesAreExact: true)
        #expect(classifier.closedCaptionLabel("F I G U R E 2 Image of a seed") == "Figure 2 Image of a seed")
        #expect(classifier.closedCaptionLabel("TA B L E 1 Data for each forest") == "Table 1 Data for each forest")
        #expect(classifier.closedCaptionLabel("FIGURE 3 | Results") == "FIGURE 3 | Results")
        #expect(classifier.closedCaptionLabel("Fig. 4. The diagram") == "Fig. 4. The diagram")
        #expect(classifier.captionLabel("Table 1 Data for each forest") == .table)
        #expect(classifier.captionLabel("Figure 3 shows the experimental results") == nil)
    }

    @Test(arguments: [
        ("02-two-column-physics", 8, "Submitted 17 June 2022"),
        ("03-two-column-social-science", 0, "RECEIVED 31 March 2022"),
        ("04-single-column-math", 1, "On an edge with"),
        ("04-single-column-math", 12, "be the standard basis")
    ])
    func proseAndDateBlocksAreNotTables(name: String, page: Int, snippet: String) async throws {
        let text = try await TextExtractionChain.make().extract(page: page, of: fixture(name))
        let block = try #require(text.blocks.first { $0.text.contains(snippet) })
        #expect(block.kind == .paragraph)
        #expect(!text.blocks.contains { $0.kind == .table })
    }
}
