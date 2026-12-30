// Finds figure regions next to figure captions from page ink and drops text labels inside them.
import CoreGraphics
import Foundation

struct InkMap: Sendable {
    let width: Int
    let height: Int
    let scale: CGFloat
    private let ink: [Bool]

    init(gray: [UInt8], width: Int, height: Int, scale: CGFloat) {
        var histogram = [Int](repeating: 0, count: 32)
        for value in gray { histogram[Int(value) / 8] += 1 }
        let mode = histogram.indices.max { histogram[$0] < histogram[$1] } ?? 31
        let limit = max(0, mode * 8 - 28)
        self.width = width
        self.height = height
        self.scale = scale
        self.ink = gray.map { Int($0) < limit }
    }

    private func columns(_ rect: CGRect) -> ClosedRange<Int>? {
        let low = max(0, Int((rect.minX * scale).rounded(.down)))
        let high = min(width - 1, Int((rect.maxX * scale).rounded(.up)) - 1)
        return low <= high ? low...high : nil
    }

    private func rows(_ rect: CGRect) -> ClosedRange<Int>? {
        let low = max(0, height - Int((rect.maxY * scale).rounded(.up)))
        let high = min(height - 1, height - Int((rect.minY * scale).rounded(.down)) - 1)
        return low <= high ? low...high : nil
    }

    func components(excluding masks: [CGRect], reach: Int = 1) -> [CGRect] {
        let cell = max(1, Int((4 * scale).rounded()))
        var hidden = [Bool](repeating: false, count: width * height)
        for mask in masks {
            let grown = mask.insetBy(dx: -1.5, dy: -1.5)
            guard let maskColumns = columns(grown), let maskRows = rows(grown) else { continue }
            for y in maskRows {
                for x in maskColumns { hidden[y * width + x] = true }
            }
        }
        let gridWidth = (width + cell - 1) / cell
        let gridHeight = (height + cell - 1) / cell
        var filled = [Bool](repeating: false, count: gridWidth * gridHeight)
        for y in 0..<height {
            for x in 0..<width where ink[y * width + x] && !hidden[y * width + x] {
                filled[(y / cell) * gridWidth + x / cell] = true
            }
        }
        var seen = [Bool](repeating: false, count: filled.count)
        var result: [CGRect] = []
        for start in filled.indices where filled[start] && !seen[start] {
            var queue = [start]
            seen[start] = true
            var minX = Int.max, maxX = -1, minY = Int.max, maxY = -1
            var next = 0
            while next < queue.count {
                let current = queue[next]
                next += 1
                let x = current % gridWidth
                let y = current / gridWidth
                minX = min(minX, x)
                maxX = max(maxX, x)
                minY = min(minY, y)
                maxY = max(maxY, y)
                for otherY in max(0, y - reach)...min(gridHeight - 1, y + reach) {
                    for otherX in max(0, x - reach)...min(gridWidth - 1, x + reach) {
                        let other = otherY * gridWidth + otherX
                        guard filled[other], !seen[other] else { continue }
                        seen[other] = true
                        queue.append(other)
                    }
                }
            }
            let size = CGFloat(cell) / scale
            let top = CGFloat(height) / scale - CGFloat(minY) * size
            result.append(CGRect(
                x: CGFloat(minX) * size,
                y: top - CGFloat(maxY - minY + 1) * size,
                width: CGFloat(maxX - minX + 1) * size,
                height: CGFloat(maxY - minY + 1) * size
            ))
        }
        return result
    }
}

struct FigureRegionDetector: Sendable {
    var minimumSize = CGSize(width: 40, height: 30)

    func figureCaptions(in blocks: [TextBlock]) -> [TextBlock] {
        let labels = BlockClassifier(sizesAreExact: true)
        return blocks.filter { $0.kind == .caption && labels.captionLabel($0.text) == .figure }
    }

    func blocks(addingFiguresTo blocks: [TextBlock], ink: InkMap, pageSize: CGSize) -> [TextBlock] {
        let captions = figureCaptions(in: blocks)
        guard !captions.isEmpty else { return blocks }
        let width = PageColumns(blocks: blocks).extent(ofColumn: 0).width
        let solids = blocks.filter { isSolid($0, bandWidth: width) }
        let margins = blocks.filter { $0.kind == .other && inMargin($0, pageSize: pageSize) }
        let head = margins.filter { $0.bounds.midY > 0.5 * pageSize.height }.map(\.bounds.minY).min().map { $0 - 3 } ?? 0.97 * pageSize.height
        let foot = margins.filter { $0.bounds.midY < 0.5 * pageSize.height }.map(\.bounds.maxY).max().map { $0 + 3 } ?? 0.03 * pageSize.height
        let edges = [
            CGRect(x: 0, y: head, width: pageSize.width, height: pageSize.height - head),
            CGRect(x: 0, y: 0, width: pageSize.width, height: foot)
        ]
        let pieces = ink.components(excluding: blocks.map(\.bounds) + edges).filter { $0.width >= 8 && $0.height >= 8 }
        var groups = [CGRect](repeating: .null, count: captions.count)
        var free = pieces
        for piece in pieces {
            let nearest = captions.indices.min { seedGap(piece, captions[$0].bounds) < seedGap(piece, captions[$1].bounds) }
            guard let nearest, seedGap(piece, captions[nearest].bounds) <= seedReach else { continue }
            guard !crossesSolid(piece.union(captions[nearest].bounds), solids: solids, except: captions[nearest]) else { continue }
            groups[nearest] = groups[nearest].union(piece)
            free.removeAll { $0 == piece }
        }
        var grew = true
        while grew {
            grew = false
            for piece in free {
                let candidates = groups.indices.filter { !groups[$0].isNull && gap(piece, groups[$0]) <= growReach }
                guard let nearest = candidates.min(by: { gap(piece, groups[$0]) < gap(piece, groups[$1]) }) else { continue }
                guard !crossesSolid(groups[nearest].union(piece), solids: solids, except: captions[nearest]) else { continue }
                groups[nearest] = groups[nearest].union(piece)
                free.removeAll { $0 == piece }
                grew = true
            }
        }
        var result = blocks.sorted { $0.order < $1.order }
        for (caption, group) in zip(captions, groups) {
            guard !group.isNull else { continue }
            var bounds = group
            for _ in 0..<3 {
                let reach = bounds.insetBy(dx: -6, dy: -6)
                let labels = result.filter { $0 != caption && !isSolid($0, bandWidth: width) && $0.kind != .other || $0.kind == .other && !inMargin($0, pageSize: pageSize) }
                    .filter { $0.bounds.intersects(reach) && $0.text.count < 60 }
                let grown = labels.reduce(bounds) { $0.union($1.bounds) }
                guard grown != bounds, !crossesSolid(grown, solids: solids, except: caption) else { break }
                bounds = grown
            }
            bounds = trimmed(bounds, around: caption.bounds)
            guard bounds.width >= minimumSize.width, bounds.height >= minimumSize.height else { continue }
            result.removeAll { block in
                block != caption && !solids.contains(block) && bounds.contains(CGPoint(x: block.bounds.midX, y: block.bounds.midY))
            }
            guard let index = result.firstIndex(of: caption) else { continue }
            let figure = TextBlock(text: "", kind: .figure, bounds: bounds.insetBy(dx: -2, dy: -2), order: 0)
            let captionFirst = caption.bounds.midY > bounds.maxY
            result.insert(figure, at: captionFirst ? index + 1 : index)
        }
        return result.enumerated().map { index, block in
            TextBlock(text: block.text, kind: block.kind, bounds: block.bounds, order: index, scripts: block.scripts)
        }
    }

    func blocks(addingLoneFigureTo blocks: [TextBlock], ink: InkMap, pageSize: CGSize) -> [TextBlock] {
        let width = PageColumns(blocks: blocks).extent(ofColumn: 0).width
        let solids = blocks.filter { isSolid($0, bandWidth: width) }
        let edges = [
            CGRect(x: 0, y: 0.92 * pageSize.height, width: pageSize.width, height: 0.08 * pageSize.height),
            CGRect(x: 0, y: 0, width: pageSize.width, height: 0.08 * pageSize.height),
            CGRect(x: 0, y: 0, width: 0.04 * pageSize.width, height: pageSize.height),
            CGRect(x: 0.96 * pageSize.width, y: 0, width: 0.04 * pageSize.width, height: pageSize.height)
        ]
        let pieces = ink.components(excluding: blocks.map(\.bounds) + edges).filter { $0.width >= 8 && $0.height >= 8 }
        let free = { (rect: CGRect) in !solids.contains { $0.bounds.insetBy(dx: 4, dy: 4).intersects(rect) } }
        let seeds = pieces.filter { $0.width >= 120 && $0.height >= 90 && $0.width <= 0.9 * pageSize.width && $0.height <= 0.6 * pageSize.height && free($0) }
        guard seeds.count == 1, var bounds = seeds.first else { return blocks }
        var grew = true
        while grew {
            grew = false
            for piece in pieces where !bounds.contains(piece) && gap(piece, bounds) <= growReach && free(bounds.union(piece)) {
                bounds = bounds.union(piece)
                grew = true
            }
        }
        var result = blocks.sorted { $0.order < $1.order }
        for _ in 0..<3 {
            let reach = bounds.insetBy(dx: -8, dy: -8)
            let labels = result.filter { !solids.contains($0) && !inMargin($0, pageSize: pageSize) && $0.bounds.intersects(reach) && $0.text.count < 60 }
            let grown = labels.reduce(bounds) { $0.union($1.bounds) }
            guard grown != bounds, free(grown) else { break }
            bounds = grown
        }
        let inside = { (block: TextBlock) in !solids.contains(block) && bounds.contains(CGPoint(x: block.bounds.midX, y: block.bounds.midY)) }
        let index = result.firstIndex(where: inside) ?? result.firstIndex { $0.bounds.maxY < bounds.minY && !inMargin($0, pageSize: pageSize) } ?? result.count
        let kept = result.enumerated().filter { !inside($0.element) }
        let position = kept.filter { $0.offset < index }.count
        result = kept.map(\.element)
        result.insert(TextBlock(text: "", kind: .figure, bounds: bounds.insetBy(dx: -2, dy: -2), order: 0), at: position)
        return result.enumerated().map { index, block in
            TextBlock(text: block.text, kind: block.kind, bounds: block.bounds, order: index, scripts: block.scripts)
        }
    }

    private var seedReach: CGFloat { 80 }
    private var growReach: CGFloat { 30 }

    private func gap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let dx = max(0, max(a.minX, b.minX) - min(a.maxX, b.maxX))
        let dy = max(0, max(a.minY, b.minY) - min(a.maxY, b.maxY))
        return (dx * dx + dy * dy).squareRoot()
    }

    private func seedGap(_ piece: CGRect, _ caption: CGRect) -> CGFloat {
        let below = piece.maxY <= caption.minY + 2
        return (below ? 6 : 1) * gap(piece, caption)
    }

    private func crossesSolid(_ rect: CGRect, solids: [TextBlock], except caption: TextBlock) -> Bool {
        solids.contains { $0 != caption && $0.bounds.insetBy(dx: 4, dy: 4).intersects(rect) }
    }

    private func inMargin(_ block: TextBlock, pageSize: CGSize) -> Bool {
        block.bounds.minY > 0.92 * pageSize.height || block.bounds.maxY < 0.08 * pageSize.height
    }

    private func trimmed(_ bounds: CGRect, around caption: CGRect) -> CGRect {
        guard bounds.intersects(caption) else { return bounds }
        var result = bounds
        if caption.midY < bounds.minY + 0.2 * bounds.height {
            result.origin.y = caption.maxY
            result.size.height = bounds.maxY - caption.maxY
        } else if caption.midY > bounds.maxY - 0.2 * bounds.height {
            result.size.height = caption.minY - bounds.minY
        }
        return result
    }

    private func isSolid(_ block: TextBlock, bandWidth: CGFloat) -> Bool {
        switch block.kind {
        case .caption, .table, .footnote, .figure:
            return true
        case .other:
            return false
        case .heading, .paragraph, .equation:
            return block.text.count >= 60 && block.bounds.width >= 0.45 * bandWidth
        }
    }
}
