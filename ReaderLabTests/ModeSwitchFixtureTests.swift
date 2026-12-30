// Checks that switching between reflowed and column view keeps the reading position on every fixture.
import CoreGraphics
import Foundation
import Synchronization
import Testing
@testable import ReaderLab

private final class PositionLog: Sendable {
    private let last = Mutex<ReadingPosition?>(nil)

    var value: ReadingPosition? {
        last.withLock { $0 }
    }

    var events: ReadingEvents {
        ReadingEvents(onSelection: { _ in }, onReferenceMention: { _ in }, onPositionChange: { [self] position in
            last.withLock { $0 = position }
        })
    }
}

@MainActor
struct ModeSwitchFixtureTests {
    private let extractor = TextExtractionChain.make()

    private func settle(_ model: ColumnReadingModel, steps: Int) async throws {
        for _ in 0..<2000 where model.stepCount < steps {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(model.stepCount >= steps)
    }

    @Test(arguments: [
        ("01-two-column-ecology", 14, [1, 6, 12]),
        ("02-two-column-physics", 9, [0, 4, 7]),
        ("03-two-column-social-science", 17, [0, 5, 13]),
        ("04-single-column-math", 19, [0, 9, 17]),
        ("05-scanned-medicine", 5, [1, 3])
    ])
    func switchingModesKeepsThePosition(name: String, pageCount: Int, pages: [Int]) async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: Fixture.url(name), pageCount: pageCount)
        for page in pages {
            let reflowedLog = PositionLog()
            let reflowed = ReflowedReadingModel(paper: paper, extractor: extractor, renderer: PageImageRenderer(), events: reflowedLog.events)
            await reflowed.load(page: page)
            let prose = (reflowed.items[page] ?? []).filter { $0.kind == .paragraph && $0.text.split(separator: " ").count >= 12 }
            let target = try #require(prose.isEmpty ? nil : prose[prose.count / 2], "No paragraph on \(name) page \(page)")
            reflowed.scroll(to: ReadingPosition(pageIndex: page, anchor: TextAnchorService().anchor(forStartOf: target.text, pageIndex: page), mode: .reflowed))
            #expect(reflowed.jump?.id == target.id)
            let leaving = try #require(reflowedLog.value)
            #expect(leaving.pageIndex == page)

            let columnLog = PositionLog()
            let column = ColumnReadingModel(paper: paper, extractor: extractor, renderer: PageImageRenderer(), events: columnLog.events)
            column.show(ReadingPosition(pageIndex: leaving.pageIndex, anchor: leaving.anchor, mode: .column))
            try await settle(column, steps: 1)
            #expect(column.pageIndex == page)
            let anchor = try #require(leaving.anchor)
            #expect(TextAnchorService().matches(anchor, text: column.regionText), "Column region lost the paragraph on \(name) page \(page)")
            let focus = try #require(column.focus)
            #expect(column.region?.bounds.intersects(focus) == true)
            let returning = try #require(columnLog.value)
            #expect(returning.mode == .column)
            #expect(returning.pageIndex == page)

            let back = ReflowedReadingModel(paper: paper, extractor: extractor, renderer: PageImageRenderer(), events: PositionLog().events)
            back.scroll(to: ReadingPosition(pageIndex: returning.pageIndex, anchor: returning.anchor, mode: .reflowed))
            await back.load(page: page)
            for _ in 0..<500 where back.items[page] == nil {
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(back.jump?.id == target.id, "Reflowed view landed elsewhere on \(name) page \(page)")
        }
    }
}
