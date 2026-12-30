// Checks on fixtures that highlights made in one reading view show in the other and survive re-extraction.
import CoreGraphics
import Foundation
import Testing
@testable import ReaderLab

@MainActor
struct HighlightFixtureTests {
    private let service = TextAnchorService()
    private let silent = ReadingEvents(onSelection: { _ in }, onReferenceMention: { _ in }, onPositionChange: { _ in })

    private func settle(_ model: ColumnReadingModel) async throws {
        for _ in 0..<2000 where model.stepCount < 1 {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(model.stepCount >= 1)
    }

    private func snapshot(_ anchor: TextAnchor, paper: PaperID, color: HighlightColor = .yellow) -> HighlightSnapshot {
        HighlightSnapshot(id: HighlightID(), paperID: paper, anchor: anchor, section: nil, color: color, note: nil, dateCreated: .now, dateModified: .now)
    }

    nonisolated static let pages: [(String, Int, Int)] = [
        ("01-two-column-ecology", 14, 6),
        ("02-two-column-physics", 9, 4),
        ("03-two-column-social-science", 17, 5),
        ("04-single-column-math", 19, 9),
        ("05-scanned-medicine", 5, 1)
    ]

    @Test(arguments: pages)
    func aHighlightMadeInReflowedViewShowsInColumnViewAndSurvivesReExtraction(name: String, pageCount: Int, page: Int) async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: Fixture.url(name), pageCount: pageCount)
        let shared = ReadingHighlights()
        let reflowed = ReflowedReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        await reflowed.load(page: page)
        let prose = (reflowed.items[page] ?? []).filter { $0.kind == .paragraph && $0.breaks.isEmpty && $0.text.split(separator: " ").count >= 30 }
        let item = try #require(prose.isEmpty ? nil : prose[prose.count / 2], "No paragraph on \(name) page \(page)")
        let words = item.text.split(separator: " ")
        let quote = words[8..<20].joined(separator: " ")
        let selected = try #require(item.text.range(of: quote))
        reflowed.select(NSRange(selected, in: item.text), frame: CGRect(x: 28, y: 300, width: 346, height: 56), in: item)
        let anchor = try #require(shared.selection?.anchor)
        #expect(anchor.quoted == quote)
        #expect(anchor.pageIndex == page)
        shared.marks = [snapshot(anchor, paper: paper.id)]
        shared.clearSelection()

        let drawn = try #require(reflowed.marks(for: item).first)
        #expect(drawn.range == NSRange(selected, in: item.text))

        let column = ColumnReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        column.show(ReadingPosition(pageIndex: page, anchor: anchor, mode: .column))
        try await settle(column)
        await column.refreshMarks()
        let mark = try #require(column.marks.first, "Column view lost the highlight on \(name) page \(page)")
        let area = item.bounds.insetBy(dx: -6, dy: -6)
        #expect(mark.rects.allSatisfy { area.intersects($0) }, "Column rects left the paragraph on \(name) page \(page)")

        let fresh = try await TextExtractionChain.make().extract(page: page, of: DocumentHandle(paperID: paper.id, fileURL: paper.fileURL))
        guard case .exact = service.resolve(anchor, in: fresh) else {
            Issue.record("Anchor did not resolve exactly after re-extraction on \(name) page \(page)")
            return
        }
    }

    @Test(arguments: pages)
    func aHighlightMadeInColumnViewShowsInReflowedView(name: String, pageCount: Int, page: Int) async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: Fixture.url(name), pageCount: pageCount)
        let shared = ReadingHighlights()
        let column = ColumnReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        column.show(ReadingPosition(pageIndex: page, anchor: nil, mode: .column))
        try await settle(column)
        let text = try #require(column.pageText)
        let prose = TextAnchorService.readable(text).filter { $0.kind == .paragraph && $0.text.split(separator: " ").count >= 30 }
        let block = try #require(prose.isEmpty ? nil : prose[prose.count / 2], "No paragraph on \(name) page \(page)")
        column.layoutChanged(imageFrame: CGRect(x: 0, y: 100, width: column.pageSize.width, height: column.pageSize.height), scale: 1)
        let line = block.bounds.height / 6
        await column.beginSelection(at: CGPoint(x: block.bounds.minX + 20, y: block.bounds.maxY - line))
        await column.extendSelection(to: CGPoint(x: block.bounds.maxX - 20, y: block.bounds.minY + line))
        let selection = try #require(shared.selection, "Nothing selected on \(name) page \(page)")
        #expect(selection.source == column.selectionSource)
        #expect(!column.selectedRects.isEmpty)
        #expect(selection.frame.width > 0)
        let anchor = selection.anchor
        #expect(anchor.quoted.split(separator: " ").count >= 5)
        #expect(!anchor.quoted.contains("\n"))
        shared.marks = [snapshot(anchor, paper: paper.id, color: .sky)]
        shared.clearSelection()
        column.selectionDropped()
        #expect(column.selectedRects.isEmpty)

        let reflowed = ReflowedReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        await reflowed.load(page: page)
        let holders = (reflowed.items[page] ?? []).filter { !reflowed.marks(for: $0).isEmpty }
        let holder = try #require(holders.first, "Reflowed view lost the highlight on \(name) page \(page)")
        let mark = try #require(reflowed.marks(for: holder).first)
        let shownRange = try #require(Range(mark.range, in: holder.text))
        let shown = String(holder.text[shownRange])
        #expect(service.normalize(shown) == service.normalize(anchor.quoted))
        #expect(mark.color == .sky)

        await column.refreshMarks()
        #expect(column.marks.first?.rects.isEmpty == false)
    }
}
