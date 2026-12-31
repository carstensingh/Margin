// Chain of Responsibility locating a figure or table: caption search, bounds handlers, page fallback.
import CoreGraphics
import Foundation

struct ReferenceCaption: Sendable, Equatable {
    var block: TextBlock
    var page: PageText
}

struct ReferenceQuery: Sendable {
    var mention: ReferenceMention
    var document: DocumentHandle
    var caption: ReferenceCaption?
}

protocol ReferenceHandler: Sendable {
    var next: (any ReferenceHandler)? { get }
    func locate(_ query: ReferenceQuery) async -> ReferenceLocation
}

extension ReferenceHandler {
    func pass(_ query: ReferenceQuery) async -> ReferenceLocation {
        await (next ?? PageFallbackHandler()).locate(query)
    }
}

struct CaptionHandler: ReferenceHandler {
    let extractor: any TextExtracting
    let pages: any PageCounting
    let next: (any ReferenceHandler)?
    var reach = 3

    func locate(_ query: ReferenceQuery) async -> ReferenceLocation {
        var found = query
        let count = await pages.pageCount(of: query.document.fileURL) ?? 0
        let home = query.mention.pageIndex
        for page in Self.order(around: home, count: count) where abs(page - home) <= reach {
            guard let text = try? await extractor.extract(page: page, of: query.document) else { continue }
            if let block = Self.caption(for: query.mention, in: text) {
                found.caption = ReferenceCaption(block: block, page: text)
                break
            }
        }
        return await pass(found)
    }

    static func caption(for mention: ReferenceMention, in page: PageText) -> TextBlock? {
        page.blocks
            .sorted { $0.order < $1.order }
            .first { $0.kind == .caption && ReferenceLabel.matches(caption: $0.text, mention: mention) }
    }

    static func order(around page: Int, count: Int) -> [Int] {
        guard count > 0 else { return [] }
        var result: [Int] = []
        for distance in 0..<count {
            for candidate in distance == 0 ? [page] : [page + distance, page - distance] where candidate >= 0 && candidate < count {
                result.append(candidate)
            }
        }
        return result
    }
}

struct ImageBoundsHandler: ReferenceHandler {
    let next: (any ReferenceHandler)?

    func locate(_ query: ReferenceQuery) async -> ReferenceLocation {
        guard query.mention.kind == .figure, let caption = query.caption else { return await pass(query) }
        let figures = caption.page.blocks.filter { $0.kind == .figure }
        let captions = caption.page.blocks.filter { $0.kind == .caption && CaptionLabel.kind(of: $0.text) == .figure }
        let paired = BoundsChoice.pairs(figures, with: captions, preferAbove: true)[caption.block.order]
        guard let figure = paired ?? BoundsChoice.nearest(figures, to: caption.block, preferAbove: true) else { return await pass(query) }
        return .found(kind: .figure, pageIndex: caption.page.pageIndex, bounds: figure.bounds)
    }
}

struct StrayFigureHandler: ReferenceHandler {
    let extractor: any TextExtracting
    let pages: any PageCounting
    let next: (any ReferenceHandler)?
    var reach = 3

    func locate(_ query: ReferenceQuery) async -> ReferenceLocation {
        guard query.mention.kind == .figure, let caption = query.caption else { return await pass(query) }
        let count = await pages.pageCount(of: query.document.fileURL) ?? 0
        let home = caption.page.pageIndex
        for page in CaptionHandler.order(around: home, count: count) where page != home && abs(page - home) <= reach {
            guard let text = try? await extractor.extract(page: page, of: query.document) else { continue }
            let figures = text.blocks.filter { $0.kind == .figure }
            let captioned = text.blocks.contains { $0.kind == .caption && CaptionLabel.kind(of: $0.text) == .figure }
            if figures.count == 1, !captioned, let figure = figures.first {
                return .found(kind: .figure, pageIndex: page, bounds: figure.bounds)
            }
        }
        return await pass(query)
    }
}

struct TableBoundsHandler: ReferenceHandler {
    let next: (any ReferenceHandler)?

    func locate(_ query: ReferenceQuery) async -> ReferenceLocation {
        guard query.mention.kind == .table, let caption = query.caption else { return await pass(query) }
        let tables = caption.page.blocks.filter { $0.kind == .table }
        guard let table = BoundsChoice.nearest(tables, to: caption.block, preferAbove: false) else { return await pass(query) }
        return .found(kind: .table, pageIndex: caption.page.pageIndex, bounds: table.bounds)
    }
}

struct PageFallbackHandler: ReferenceHandler {
    let next: (any ReferenceHandler)? = nil

    func locate(_ query: ReferenceQuery) async -> ReferenceLocation {
        .unknown(pageIndex: query.caption?.page.pageIndex ?? query.mention.pageIndex)
    }
}

enum BoundsChoice {
    static func nearest(_ blocks: [TextBlock], to caption: TextBlock, preferAbove: Bool) -> TextBlock? {
        blocks.min { cost($0, caption, preferAbove) < cost($1, caption, preferAbove) }
    }

    static func pairs(_ blocks: [TextBlock], with captions: [TextBlock], preferAbove: Bool) -> [Int: TextBlock] {
        var costs: [(caption: Int, block: Int, cost: CGFloat)] = []
        for caption in captions {
            for block in blocks { costs.append((caption.order, block.order, cost(block, caption, preferAbove))) }
        }
        var result: [Int: TextBlock] = [:]
        var used: Set<Int> = []
        for entry in costs.sorted(by: { ($0.cost, $0.caption, $0.block) < ($1.cost, $1.caption, $1.block) }) where result[entry.caption] == nil && !used.contains(entry.block) {
            result[entry.caption] = blocks.first { $0.order == entry.block }
            used.insert(entry.block)
        }
        return result
    }

    private static func cost(_ block: TextBlock, _ caption: TextBlock, _ preferAbove: Bool) -> CGFloat {
        let above = block.bounds.minY >= caption.bounds.maxY - 6
        let below = block.bounds.maxY <= caption.bounds.minY + 6
        let level = min(block.bounds.maxY, caption.bounds.maxY) - max(block.bounds.minY, caption.bounds.minY)
        if !above, !below, level >= 0.5 * min(block.bounds.height, caption.bounds.height) {
            let apart = max(block.bounds.minX - caption.bounds.maxX, caption.bounds.minX - block.bounds.maxX, 0)
            return 50 + apart
        }
        let gap = above ? block.bounds.minY - caption.bounds.maxY : below ? caption.bounds.minY - block.bounds.maxY : 0
        let overlap = min(block.bounds.maxX, caption.bounds.maxX) - max(block.bounds.minX, caption.bounds.minX)
        let aside: CGFloat = overlap > 0 ? 0 : 400 - overlap
        let wrongSide: CGFloat = (preferAbove ? above : below) ? 0 : 200
        return max(gap, 0) + aside + wrongSide
    }
}

struct ReferenceLocatorChain: ReferenceLocating {
    let first: any ReferenceHandler

    static func make(extractor: any TextExtracting, pages: any PageCounting) -> ReferenceLocatorChain {
        let fallback = PageFallbackHandler()
        let tables = TableBoundsHandler(next: fallback)
        let stray = StrayFigureHandler(extractor: extractor, pages: pages, next: tables)
        let images = ImageBoundsHandler(next: stray)
        return ReferenceLocatorChain(first: CaptionHandler(extractor: extractor, pages: pages, next: images))
    }

    func locate(_ mention: ReferenceMention, in document: DocumentHandle) async -> ReferenceLocation {
        await first.locate(ReferenceQuery(mention: mention, document: document, caption: nil))
    }
}
