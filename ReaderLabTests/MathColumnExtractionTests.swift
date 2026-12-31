// Checks reading order, paragraph integrity and block kinds on hand-labelled equation pages of fixture 02.
import CoreGraphics
import Foundation
import Testing
@testable import ReaderLab

struct MathColumnExtractionTests {
    struct LabelledPage: Sendable, CustomTestStringConvertible {
        var page: Int
        var order: [String]
        var whole: [[String]]
        var maximumBlocks: Int

        var testDescription: String { "fixture 02 page index \(page)" }
    }

    static let labelled: [LabelledPage] = [
        LabelledPage(
            page: 5,
            order: [
                "can flexibly meet", "MATERIALS AND METHODS", "Decomposition of CW multimode", "instantaneous and monochromatic",
                "Note that the mode function", "A quantum filter requires", "impulse response of the filter",
                "where CW squeezing operator", "From the time-reversal symmetry", "In the following, we consider mode",
                "Then, the rotation term", "From this relation", "This equation means", "Yoshikawa et al."
            ],
            whole: [
                ["where CW squeezing operator", "are defined as"],
                ["Note that the mode function", "Fock states", "of the mode f."],
                ["instantaneous and monochromatic", "The mode functions"]
            ],
            maximumBlocks: 40
        ),
        LabelledPage(
            page: 6,
            order: [
                "The irrelevant terms com", "are Gaussian", "Fig. 4.", "which is equivalent to Eqs. 4 and 5",
                "The two-mode squeezed state", "is a Gaussian operator only", "Thus, we can generate a non-Gaussian state",
                "We derive Eq. 29", "Fig. 5."
            ],
            whole: [
                ["are Gaussian", "beam splitter, and displacement", "Eq. 3 is given by"],
                ["is a Gaussian operator only", "other orthogonal modes", "channel 1 is given by"]
            ],
            maximumBlocks: 24
        ),
        LabelledPage(
            page: 7,
            order: [
                "Thus, the decomposition of", "The irrelevant terms always commute", "The FIR filter is an interferometer",
                "We can realize arbitrary", "We can also realize", "We equally distribute the input",
                "In the TB mode experiment", "S. T. Cundiff"
            ],
            whole: [
                ["The irrelevant terms always commute", "considering decomposition", "impulse response given by"]
            ],
            maximumBlocks: 18
        )
    ]

    private func fixture(_ name: String) -> DocumentHandle {
        Fixture.document(name)
    }

    @Test(arguments: labelled)
    func blocksFollowLabelledReadingOrder(label: LabelledPage) async throws {
        let text = try await TextExtractionChain.make().extract(page: label.page, of: fixture("02-two-column-physics"))
        #expect(text.source == .pdfKit)
        var previous = -1
        for snippet in label.order {
            let position = text.blocks.firstIndex { $0.text.contains(snippet) }
            #expect(position != nil, "missing \(snippet)")
            guard let position else { continue }
            #expect(position > previous, "\(snippet) is out of order")
            previous = position
        }
    }

    @Test(arguments: labelled)
    func leftColumnComesBeforeRightColumn(label: LabelledPage) async throws {
        let text = try await TextExtractionChain.make().extract(page: label.page, of: fixture("02-two-column-physics"))
        let middle = text.blocks.reduce(CGRect.null) { $0.union($1.bounds) }.midX
        let sides = text.blocks
            .filter { $0.kind != .other && ($0.bounds.maxX <= middle + 10 || $0.bounds.minX >= middle - 10) }
            .map { $0.bounds.midX < middle }
        let firstRight = sides.firstIndex(of: false) ?? sides.count
        #expect(sides.contains(true))
        #expect(sides.contains(false))
        #expect(!sides[firstRight...].contains(true))
    }

    @Test(arguments: labelled)
    func inlineMathDoesNotFragmentParagraphs(label: LabelledPage) async throws {
        let text = try await TextExtractionChain.make().extract(page: label.page, of: fixture("02-two-column-physics"))
        #expect(text.blocks.count <= label.maximumBlocks)
        for snippets in label.whole {
            let block = text.blocks.first { $0.text.contains(snippets[0]) }
            #expect(block != nil, "missing \(snippets[0])")
            for snippet in snippets.dropFirst() {
                #expect(block?.text.contains(snippet) == true, "\(snippet) is split from \(snippets[0])")
            }
        }
    }

    @Test(arguments: labelled)
    func equationPagesHaveNoTableBlocks(label: LabelledPage) async throws {
        let text = try await TextExtractionChain.make().extract(page: label.page, of: fixture("02-two-column-physics"))
        #expect(!text.blocks.contains { $0.kind == .table })
        #expect(text.blocks.contains { $0.kind == .equation })
        #expect(text.blocks.allSatisfy { $0.bounds.minX >= 0 && $0.bounds.maxX <= 600 })
    }

    @Test(arguments: [("01-two-column-ecology", 14), ("03-two-column-social-science", 17), ("04-single-column-math", 19)])
    func otherTextFixturesStayOnThePDFKitHandler(name: String, pages: Int) async throws {
        let reader = TextExtractionActor()
        let handler = MathColumnExtractionHandler(reader: reader, next: PDFKitExtractionHandler(reader: reader, next: nil))
        for page in 0..<pages {
            let passed = try await handler.extract(page: page, of: fixture(name))
            let direct = try await reader.pdfKitText(page: page, of: fixture(name))
            #expect(passed == direct)
        }
    }

    @Test func mathColumnHandlerClaimsOnlyEquationDensePages() async throws {
        let handler = MathColumnExtractionHandler(reader: TextExtractionActor(), next: RecordingExtractionHandler())
        let next = try #require(handler.next as? RecordingExtractionHandler)
        _ = try await handler.extract(page: 5, of: fixture("02-two-column-physics"))
        #expect(await next.log.pages.isEmpty)
        _ = try await handler.extract(page: 0, of: fixture("02-two-column-physics"))
        _ = try await handler.extract(page: 0, of: fixture("05-scanned-medicine"))
        #expect(await next.log.pages == [0, 0])
    }
}
