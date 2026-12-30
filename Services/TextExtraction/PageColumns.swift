// Finds the column gutters of a page from its text blocks and assigns blocks to columns.
import CoreGraphics
import Foundation

struct PageColumns: Sendable {
    let gutters: [CGFloat]
    let content: CGRect
    private let extents: [Int: CGRect]

    init(blocks: [TextBlock]) {
        let readable = blocks.filter { $0.kind != .other && !$0.bounds.isNull && !$0.bounds.isEmpty }
        let drafts = readable.map { block in
            LayoutDraft(lines: [LayoutLine(text: "", bounds: block.bounds, fontSize: 0, pieces: 1, isDisplayMath: false)], preset: nil)
        }
        let found = PageLayoutAnalyzer(sizesAreExact: true).gutters(in: drafts)
        gutters = found
        content = readable.reduce(CGRect.null) { $0.union($1.bounds) }
        var extents: [Int: CGRect] = [:]
        for block in readable {
            let bounds = block.bounds
            guard !found.contains(where: { bounds.minX < $0 - 25 && bounds.maxX > $0 + 25 }) else { continue }
            let index = found.filter { $0 <= bounds.midX }.count
            extents[index] = (extents[index] ?? .null).union(bounds)
        }
        self.extents = extents
    }

    func column(of rect: CGRect) -> Int? {
        let spans = gutters.contains { rect.minX < $0 - 25 && rect.maxX > $0 + 25 }
        return spans ? nil : gutters.filter { $0 <= rect.midX }.count
    }

    func extent(ofColumn index: Int?) -> CGRect {
        index.flatMap { extents[$0] } ?? content
    }
}
