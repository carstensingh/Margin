// Checks the heading, caption and figure repairs the Outline and popups need on the fixtures.
import CoreGraphics
import Foundation
import Testing
@testable import ReaderLab

struct OutlineExtractionFixtureTests {
    private let extractor = TextExtractionChain.make()

    private func blocks(_ name: String, page: Int) async throws -> [TextBlock] {
        try await extractor.extract(page: page, of: Fixture.document(name)).blocks.sorted { $0.order < $1.order }
    }

    @Test func fixture01HeadingsReadAsPrinted() async throws {
        let introduction = try await blocks("01-two-column-ecology", page: 1).filter { $0.kind == .heading }.map(\.text)
        #expect(introduction.contains("1 | INTRODUCTION"))
        let methods = try await blocks("01-two-column-ecology", page: 2).filter { $0.kind == .heading }.map(\.text)
        #expect(methods.contains("2 | MATERIALS AND METHODS"))
        let discussion = try await blocks("01-two-column-ecology", page: 8)
        #expect(discussion.contains { $0.kind == .heading && $0.text == "4 | DISCUSSION" })
        #expect(!discussion.contains { $0.kind == .paragraph && $0.bounds.width > 300 })
        let references = try await blocks("01-two-column-ecology", page: 12).filter { $0.kind == .heading }.map(\.text)
        #expect(references.contains("REFERENCES"))
    }

    @Test func fixture03CaptionsCarryTheirText() async throws {
        for (page, label) in [(7, "FIGURE 1"), (8, "FIGURE 2"), (8, "FIGURE 3"), (9, "FIGURE 4"), (10, "FIGURE 5")] {
            let captions = try await blocks("03-two-column-social-science", page: page).filter { $0.kind == .caption }
            let caption = try #require(captions.first { $0.text.hasPrefix(label) })
            #expect(caption.text.count > 40, "\(label) is only \(caption.text)")
        }
    }

    @Test func fixture05HistogramIsAFigureWithoutACaption() async throws {
        let page = try await blocks("05-scanned-medicine", page: 3)
        let figures = page.filter { $0.kind == .figure }
        #expect(figures.count == 1)
        #expect(!page.contains { $0.kind == .caption })
        #expect((figures.first?.bounds.width ?? 0) > 200)
        #expect(!page.contains { $0.kind == .heading && $0.text.contains("30-") })
        for other in [0, 2, 4] {
            let blocks = try await blocks("05-scanned-medicine", page: other)
            #expect(!blocks.contains { $0.kind == .figure }, "Page \(other) should have no figure")
        }
    }
}
