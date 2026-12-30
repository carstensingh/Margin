// Detects equation-dense column pages and rebuilds their text lines per column by baseline.
import CoreGraphics
import Foundation

struct MathColumnLayout: Sendable {
    var minimumGlyphRuns = 30
    var minimumGlyphShare = 0.2

    func glyphRuns(in fragments: [TextFragment]) -> Int {
        fragments.filter { isGlyphRun($0) }.count
    }

    func gutter(in fragments: [TextFragment], pageSize: CGSize) -> ClosedRange<CGFloat>? {
        let wide = fragments.filter { $0.bounds.width >= 0.2 * pageSize.width && $0.bounds.minX >= 0 && $0.bounds.maxX <= pageSize.width }
        let count = Int(pageSize.width.rounded(.up)) + 1
        guard count > 100, wide.count >= 8 else { return nil }
        var coverage = [CGFloat](repeating: 0, count: count)
        for fragment in wide {
            let start = max(0, Int(fragment.bounds.minX.rounded(.up)))
            let end = min(count - 1, Int(fragment.bounds.maxX.rounded(.down)))
            guard start <= end else { continue }
            for x in start...end { coverage[x] += fragment.bounds.height }
        }
        let peak = coverage.max() ?? 0
        guard peak > 0 else { return nil }
        var best: ClosedRange<CGFloat>?
        var runStart: Int?
        let first = Int(0.3 * pageSize.width)
        let last = Int(0.7 * pageSize.width)
        for x in first...(last + 1) {
            let low = x <= last && coverage[x] <= 0.12 * peak
            if low, runStart == nil { runStart = x }
            guard !low, let start = runStart else { continue }
            runStart = nil
            let run = CGFloat(start)...CGFloat(x - 1)
            let width = run.upperBound - run.lowerBound
            if width >= 4, width > (best.map { $0.upperBound - $0.lowerBound } ?? 0) { best = run }
        }
        guard let best else { return nil }
        let middle = (best.lowerBound + best.upperBound) / 2
        let left = wide.filter { $0.bounds.maxX <= middle + 2 }.count
        let right = wide.filter { $0.bounds.minX >= middle - 2 }.count
        guard Double(left) >= 0.2 * Double(wide.count), Double(right) >= 0.2 * Double(wide.count) else { return nil }
        return best
    }

    private func usable(_ fragments: [TextFragment]) -> [TextFragment] {
        fragments.filter { fragment in
            let trimmed = fragment.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return !trimmed.isEmpty && !fragment.bounds.isNull && !fragment.bounds.isEmpty
        }
    }

    func applies(to fragments: [TextFragment], pageSize: CGSize) -> Bool {
        let usable = usable(fragments)
        let runs = glyphRuns(in: usable)
        guard runs >= minimumGlyphRuns, Double(runs) >= minimumGlyphShare * Double(usable.count) else { return false }
        return gutter(in: usable, pageSize: pageSize) != nil
    }

    func lines(from fragments: [TextFragment], pageSize: CGSize) -> (lines: [LayoutLine], corridors: [ClosedRange<CGFloat>])? {
        let usable = usable(fragments)
        guard applies(to: usable, pageSize: pageSize), let gutter = gutter(in: usable, pageSize: pageSize) else { return nil }
        let middle = (gutter.lowerBound + gutter.upperBound) / 2
        var spanning: [TextFragment] = []
        var left: [TextFragment] = []
        var right: [TextFragment] = []
        for fragment in usable {
            let bounds = fragment.bounds
            if bounds.minX < gutter.lowerBound - 25, bounds.maxX > gutter.upperBound + 25, bounds.minX >= 0 {
                spanning.append(fragment)
            } else if min(bounds.maxX, pageSize.width) + max(bounds.minX, 0) < 2 * middle {
                left.append(fragment)
            } else {
                right.append(fragment)
            }
        }
        let full = 0...pageSize.width
        let lines = rows(of: spanning, within: full)
            + rows(of: left, within: 0...gutter.lowerBound)
            + rows(of: right, within: gutter.upperBound...pageSize.width)
        return (lines, [gutter])
    }

    private func isGlyphRun(_ fragment: TextFragment) -> Bool {
        fragment.text.filter { !$0.isWhitespace }.count <= 3
    }

    private func bandHeight(_ fragment: TextFragment) -> CGFloat {
        min(fragment.bounds.height, 1.5 * fragment.fontSize)
    }

    private func settled(_ fragment: TextFragment, within span: ClosedRange<CGFloat>) -> TextFragment {
        let bounds = fragment.bounds
        guard bounds.minX < span.lowerBound - 1 || bounds.maxX > span.upperBound + 1 else { return fragment }
        let minX = max(bounds.minX, span.lowerBound)
        let maxX = max(minX + 1, min(bounds.maxX, span.upperBound))
        let height = bandHeight(fragment)
        var result = fragment
        result.bounds = CGRect(x: minX, y: bounds.maxY - height, width: maxX - minX, height: height)
        return result
    }

    private func rows(of group: [TextFragment], within span: ClosedRange<CGFloat>) -> [LayoutLine] {
        var rows: [(minY: CGFloat, height: CGFloat, items: [TextFragment])] = []
        let inside = group.filter { $0.bounds.minX >= span.lowerBound - 1 && $0.bounds.maxX <= span.upperBound + 1 }
        let lower = inside.map(\.bounds.minX).min() ?? span.lowerBound
        let upper = max(lower, inside.map(\.bounds.maxX).max() ?? span.upperBound)
        let content = max(lower, span.lowerBound)...max(lower, min(upper, span.upperBound))
        let widestFirst = group.map { settled($0, within: content) }.sorted { $0.bounds.width > $1.bounds.width }
        let anchors = widestFirst.filter { $0.bounds.width >= 4 * $0.fontSize }
        let rest = widestFirst.filter { $0.bounds.width < 4 * $0.fontSize }
        for fragment in anchors {
            let tolerance = 0.25 * fragment.fontSize
            if let index = rows.firstIndex(where: { abs($0.minY - fragment.bounds.minY) <= tolerance }) {
                rows[index].items.append(fragment)
            } else {
                rows.append((fragment.bounds.minY, bandHeight(fragment), [fragment]))
            }
        }
        for fragment in rest {
            var best: (index: Int, overlap: CGFloat)?
            for (index, row) in rows.enumerated() {
                let overlap = min(row.minY + row.height, fragment.bounds.maxY) - max(row.minY, fragment.bounds.minY)
                guard overlap >= 0.3 * min(row.height, fragment.bounds.height) else { continue }
                let aligned = abs(row.minY - fragment.bounds.minY) <= 0.25 * fragment.fontSize
                let score = overlap + (aligned ? row.height : 0)
                if score > (best?.overlap ?? 0) { best = (index, score) }
            }
            if let best {
                rows[best.index].items.append(fragment)
            } else {
                rows.append((fragment.bounds.minY, bandHeight(fragment), [fragment]))
            }
        }
        var merged: [(minY: CGFloat, height: CGFloat, items: [TextFragment])] = []
        for row in rows.sorted(by: { $0.minY > $1.minY }) {
            if let last = merged.last {
                let overlap = min(last.minY + last.height, row.minY + row.height) - max(last.minY, row.minY)
                if overlap >= 0.6 * min(last.height, row.height) {
                    merged[merged.count - 1].items += row.items
                    continue
                }
            }
            merged.append(row)
        }
        return merged.map { row in
            let items = row.items.sorted { $0.bounds.minX < $1.bounds.minX }
            let text = items
                .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
                .joined(separator: " ")
                .replacing(#/\s+/#, with: " ")
            let minX = items.map(\.bounds.minX).min() ?? 0
            let maxX = items.map(\.bounds.maxX).max() ?? 0
            let bounds = CGRect(x: minX, y: row.minY, width: max(1, maxX - minX), height: row.height)
            let anchors = items.filter { $0.bounds.width >= 4 * $0.fontSize }
            let longest = items.max { $0.text.count < $1.text.count }
            let size = anchors.map(\.fontSize).max() ?? longest?.fontSize ?? 0
            let rightmost = items.max { $0.bounds.maxX < $1.bounds.maxX }?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let numbered = items.count >= 2 && rightmost.firstMatch(of: #/(^|\s)\(\d+(\.\d+)*[a-z]?\)$/#) != nil
            return LayoutLine(text: text, bounds: bounds, fontSize: size, pieces: 1, isDisplayMath: numbered, display: ScriptText.display(of: items))
        }
    }
}
