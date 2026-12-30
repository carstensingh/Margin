// Clusters a page's text blocks into column regions in reading order for column stepping.
import CoreGraphics
import Foundation

struct ColumnRegion: Sendable, Equatable {
    var bounds: CGRect
    var firstOrder: Int
    var lastOrder: Int
}

struct ColumnRegionClustering: Sendable {
    func regions(for page: PageText, pageSize: CGSize) -> [ColumnRegion] {
        let readable = page.blocks
            .filter { $0.kind != .other && !$0.bounds.isNull && !$0.bounds.isEmpty }
            .sorted { $0.order < $1.order }
        guard !readable.isEmpty else {
            return [ColumnRegion(bounds: CGRect(origin: .zero, size: pageSize), firstOrder: 0, lastOrder: 0)]
        }
        let columns = PageColumns(blocks: readable)

        var regions: [ColumnRegion] = []
        var openKey: Int?
        let spanningKey = -1
        for block in readable {
            let column = columns.column(of: block.bounds)
            let key = column ?? spanningKey
            if openKey == key, !regions.isEmpty {
                regions[regions.count - 1].bounds = regions[regions.count - 1].bounds.union(block.bounds)
                regions[regions.count - 1].lastOrder = block.order
            } else {
                regions.append(ColumnRegion(bounds: block.bounds, firstOrder: block.order, lastOrder: block.order))
                openKey = key
            }
            let frame = columns.extent(ofColumn: column)
            regions[regions.count - 1].bounds.origin.x = frame.minX
            regions[regions.count - 1].bounds.size.width = frame.width
        }
        return regions
    }
}
