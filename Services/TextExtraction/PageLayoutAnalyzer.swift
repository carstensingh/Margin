// Turns positioned text fragments of one page into text blocks in reading order, columns included.
import CoreGraphics
import Foundation

struct TextFragment: Sendable, Equatable {
    var text: String
    var bounds: CGRect
    var fontSize: CGFloat
    var display: String?
}

struct LayoutLine: Sendable, Equatable {
    var text: String
    var bounds: CGRect
    var fontSize: CGFloat
    var pieces: Int
    var cells = 1
    var isDisplayMath: Bool
    var display: String?
}

struct LayoutDraft: Sendable, Equatable {
    var lines: [LayoutLine]
    var preset: TextBlock?

    var bounds: CGRect {
        if let preset { return preset.bounds }
        return lines.reduce(CGRect.null) { $0.union($1.bounds) }
    }

    var fontSize: CGFloat {
        let longest = lines.max { $0.text.count < $1.text.count }
        return longest?.fontSize ?? 0
    }

    var isDisplayMath: Bool {
        !lines.isEmpty && lines.allSatisfy(\.isDisplayMath)
    }

    var lineHeight: CGFloat {
        let heights = lines.map(\.bounds.height).sorted()
        return heights.isEmpty ? 0 : heights[heights.count / 2]
    }
}

struct PageLayoutAnalyzer: Sendable {
    var sizesAreExact: Bool

    func blocks(from fragments: [TextFragment], presets: [TextBlock], pageSize: CGSize) -> [TextBlock] {
        let usable = fragments.filter { fragment in
            let trimmed = fragment.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let insidePreset = presets.contains { $0.bounds.insetBy(dx: -2, dy: -2).contains(fragment.bounds) }
            return !trimmed.isEmpty && !fragment.bounds.isNull && !fragment.bounds.isEmpty && !insidePreset
        }
        let rows = makeRows(usable)
        let corridors = pageCorridors(rows)
        let lines = makeLines(rows, corridors: corridors)
        return blocks(fromLines: lines, corridors: corridors, presets: presets, pageSize: pageSize)
    }

    func blocks(fromLines lines: [LayoutLine], corridors: [ClosedRange<CGFloat>], presets: [TextBlock], pageSize: CGSize) -> [TextBlock] {
        var drafts = makeDrafts(lines, corridors: corridors)
        drafts = mergeTouchingDrafts(drafts, lines: lines, corridors: corridors)
        drafts = drafts.flatMap(splitAtIndents)
        drafts += presets.map { LayoutDraft(lines: [], preset: $0) }
        let ordered = order(drafts)
        let blocks = BlockClassifier(sizesAreExact: sizesAreExact).classify(ordered, pageSize: pageSize)
        return ScriptText.restyled(blocks, lines: lines)
    }

    private func sameSize(_ a: CGFloat, _ b: CGFloat) -> Bool {
        if sizesAreExact { return abs(a - b) <= 0.45 }
        return abs(a - b) <= 0.3 * max(a, b)
    }

    private func verticalOverlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        max(0, min(a.maxY, b.maxY) - max(a.minY, b.minY))
    }

    private func horizontalOverlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        max(0, min(a.maxX, b.maxX) - max(a.minX, b.minX))
    }

    private func makeRows(_ fragments: [TextFragment]) -> [[TextFragment]] {
        var rows: [(band: CGRect, widest: CGFloat, items: [TextFragment])] = []
        for fragment in fragments.sorted(by: { $0.bounds.midY > $1.bounds.midY }) {
            var best: (index: Int, share: CGFloat)?
            for (index, row) in rows.enumerated() {
                let share = verticalOverlap(fragment.bounds, row.band) / min(fragment.bounds.height, row.band.height)
                if share >= 0.5, share > (best?.share ?? 0) { best = (index, share) }
            }
            if let best {
                rows[best.index].items.append(fragment)
                if fragment.bounds.width > rows[best.index].widest {
                    rows[best.index].widest = fragment.bounds.width
                    rows[best.index].band = fragment.bounds
                }
            } else {
                rows.append((fragment.bounds, fragment.bounds.width, [fragment]))
            }
        }
        return rows
            .sorted { $0.band.midY > $1.band.midY }
            .map { $0.items.sorted { $0.bounds.minX < $1.bounds.minX } }
    }

    private func rowBand(_ row: [TextFragment]) -> CGRect {
        row.max { $0.bounds.width < $1.bounds.width }?.bounds ?? .null
    }

    private func hasBreak(_ row: [TextFragment], at x: CGFloat) -> Bool {
        let left = row.contains { $0.bounds.maxX <= x + 1 }
        let right = row.contains { $0.bounds.minX >= x - 1 }
        let crossing = row.contains { $0.bounds.minX < x - 1 && $0.bounds.maxX > x + 1 }
        return left && right && !crossing
    }

    private func breakRows(_ rows: [[TextFragment]], row index: Int, at x: CGFloat) -> [Int] {
        var found = [index]
        for step in [-1, 1] {
            var current = index
            var oneSided = 0
            while true {
                let neighbor = current + step
                guard rows.indices.contains(neighbor) else { break }
                let here = rowBand(rows[current])
                let there = rowBand(rows[neighbor])
                let distance = abs(here.midY - there.midY)
                guard distance <= 2.2 * max(here.height, there.height) else { break }
                if hasBreak(rows[neighbor], at: x) {
                    found.append(neighbor)
                    oneSided = 0
                } else {
                    let crossing = rows[neighbor].contains { $0.bounds.minX < x - 1 && $0.bounds.maxX > x + 1 }
                    oneSided += 1
                    guard !crossing, oneSided <= 2 else { break }
                }
                current = neighbor
            }
        }
        return found
    }

    private func pageCorridors(_ rows: [[TextFragment]]) -> [ClosedRange<CGFloat>] {
        var candidates: [ClosedRange<CGFloat>] = []
        for (index, row) in rows.enumerated() {
            for (left, right) in zip(row, row.dropFirst()) {
                let gap = right.bounds.minX - left.bounds.maxX
                guard gap >= 4 else { continue }
                let middle = left.bounds.maxX + gap / 2
                let run = breakRows(rows, row: index, at: middle)
                guard run.count >= 4 else { continue }
                var lower = -CGFloat.infinity
                var upper = CGFloat.infinity
                for member in run {
                    for fragment in rows[member] {
                        if fragment.bounds.maxX <= middle + 1 { lower = max(lower, fragment.bounds.maxX) }
                        if fragment.bounds.minX >= middle - 1 { upper = min(upper, fragment.bounds.minX) }
                    }
                }
                if upper - lower >= 4 { candidates.append(lower...upper) }
            }
        }
        var corridors: [ClosedRange<CGFloat>] = []
        for candidate in candidates.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if let last = corridors.last, last.overlaps(candidate) {
                let lower = max(last.lowerBound, candidate.lowerBound)
                let upper = min(last.upperBound, candidate.upperBound)
                corridors[corridors.count - 1] = lower...max(lower, upper)
            } else {
                corridors.append(candidate)
            }
        }
        return corridors
    }

    private func crosses(_ rect: CGRect, _ corridor: ClosedRange<CGFloat>) -> Bool {
        rect.minX < corridor.lowerBound - 25 && rect.maxX > corridor.upperBound + 25
    }

    private func isEquationNumber(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespaces).wholeMatch(of: #/\(\d+(\.\d+)*[a-z]?\)/#) != nil
    }

    private func makeLines(_ rows: [[TextFragment]], corridors: [ClosedRange<CGFloat>]) -> [LayoutLine] {
        var lines: [LayoutLine] = []
        for (index, row) in rows.enumerated() {
            var group: [TextFragment] = []
            for fragment in row {
                guard let last = group.last else {
                    group = [fragment]
                    continue
                }
                let groupMaxX = group.map(\.bounds.maxX).max() ?? last.bounds.maxX
                let gap = fragment.bounds.minX - groupMaxX
                let height = min(last.bounds.height, fragment.bounds.height)
                if shouldMerge(gap: gap, height: height, left: group, right: fragment, rows: rows, row: index, corridors: corridors) {
                    group.append(fragment)
                } else {
                    lines.append(line(from: group))
                    group = [fragment]
                }
            }
            if !group.isEmpty { lines.append(line(from: group)) }
        }
        return lines
    }

    private func shouldMerge(
        gap: CGFloat,
        height: CGFloat,
        left: [TextFragment],
        right: TextFragment,
        rows: [[TextFragment]],
        row: Int,
        corridors: [ClosedRange<CGFloat>]
    ) -> Bool {
        if gap <= 0.35 * height { return true }
        let leftMaxX = left.map(\.bounds.maxX).max() ?? 0
        let leftWidth = leftMaxX - (left.map(\.bounds.minX).min() ?? 0)
        let middle = leftMaxX + gap / 2
        if breakRows(rows, row: row, at: middle).count >= 4 { return false }
        let onCorridor = corridors.contains { $0.lowerBound >= leftMaxX - 3 && $0.upperBound <= right.bounds.minX + 3 }
        if onCorridor, isEquationNumber(right.text) || (leftWidth >= 6 * height && right.bounds.width >= 6 * height) { return false }
        if gap <= 2.4 * height { return true }
        if isEquationNumber(right.text) { return true }
        let tiny = min(leftWidth, right.bounds.width) <= 1.2 * height
        return tiny && gap <= 6 * height
    }

    private func line(from group: [TextFragment]) -> LayoutLine {
        let text = group
            .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .joined(separator: " ")
            .replacing(#/\s+/#, with: " ")
        let bounds = group.reduce(CGRect.null) { $0.union($1.bounds) }
        let longest = group.max { $0.text.count < $1.text.count }
        let numbered = group.count >= 2 && text.firstMatch(of: #/\s\(\d+(\.\d+)*[a-z]?\)$/#) != nil
        var cells = 1
        for (left, right) in zip(group, group.dropFirst()) where right.bounds.minX - left.bounds.maxX >= 0.6 * min(left.bounds.height, right.bounds.height) {
            cells += 1
        }
        return LayoutLine(
            text: text,
            bounds: bounds,
            fontSize: longest?.fontSize ?? 0,
            pieces: group.count,
            cells: cells,
            isDisplayMath: numbered,
            display: ScriptText.display(of: group)
        )
    }

    private func hasRowSibling(_ line: LayoutLine, in lines: [LayoutLine]) -> Bool {
        lines.contains { other in
            other != line
                && horizontalOverlap(other.bounds, line.bounds) <= 0
                && verticalOverlap(other.bounds, line.bounds) >= 0.5 * min(other.bounds.height, line.bounds.height)
        }
    }

    private func straddles(_ a: LayoutLine, _ b: LayoutLine, lines: [LayoutLine], corridors: [ClosedRange<CGFloat>]) -> Bool {
        corridors.contains { corridor in
            let aCrosses = crosses(a.bounds, corridor)
            let bCrosses = crosses(b.bounds, corridor)
            guard aCrosses != bCrosses else { return false }
            return hasRowSibling(aCrosses ? b : a, in: lines)
        }
    }

    private func reach(_ a: LayoutLine, _ b: LayoutLine) -> CGFloat {
        let byHeight = 0.5 * min(a.bounds.height, b.bounds.height)
        let bySize = (sizesAreExact ? 0.75 : 0.5) * min(a.fontSize, b.fontSize)
        return max(byHeight, bySize)
    }

    private func makeDrafts(_ lines: [LayoutLine], corridors: [ClosedRange<CGFloat>]) -> [LayoutDraft] {
        var drafts: [LayoutDraft] = []
        let sorted = lines.sorted {
            if abs($0.bounds.maxY - $1.bounds.maxY) > 1 { return $0.bounds.maxY > $1.bounds.maxY }
            return $0.bounds.minX < $1.bounds.minX
        }
        for line in sorted {
            var best: (index: Int, overlap: CGFloat)?
            for (index, draft) in drafts.enumerated() {
                guard let last = draft.lines.last else { continue }
                let overlapReach = 0.5 * min(last.bounds.height, line.bounds.height)
                let gap = last.bounds.minY - line.bounds.maxY
                guard gap <= reach(last, line), gap >= -overlapReach else { continue }
                guard sameSize(last.fontSize, line.fontSize), last.isDisplayMath == line.isDisplayMath else { continue }
                guard !straddles(last, line, lines: lines, corridors: corridors) else { continue }
                let overlap = horizontalOverlap(last.bounds, line.bounds)
                guard overlap >= 0.5 * min(last.bounds.width, line.bounds.width) else { continue }
                if overlap > (best?.overlap ?? 0) { best = (index, overlap) }
            }
            if let best {
                drafts[best.index].lines.append(line)
            } else {
                drafts.append(LayoutDraft(lines: [line], preset: nil))
            }
        }
        return drafts
    }

    private func mergeTouchingDrafts(_ input: [LayoutDraft], lines: [LayoutLine], corridors: [ClosedRange<CGFloat>]) -> [LayoutDraft] {
        var drafts = input
        var changed = true
        while changed {
            changed = false
            search: for first in drafts.indices {
                for second in drafts.indices where second > first {
                    let a = drafts[first]
                    let b = drafts[second]
                    guard sameSize(a.fontSize, b.fontSize), a.isDisplayMath == b.isDisplayMath else { continue }
                    guard !draftsStraddle(a, b, lines: lines, corridors: corridors) else { continue }
                    let overlap = horizontalOverlap(a.bounds, b.bounds)
                    guard overlap >= 0.5 * min(a.bounds.width, b.bounds.width) else { continue }
                    guard let sampleA = a.lines.first, let sampleB = b.lines.first else { continue }
                    let gap = max(a.bounds.minY, b.bounds.minY) - min(a.bounds.maxY, b.bounds.maxY)
                    guard gap <= reach(sampleA, sampleB) else { continue }
                    guard !interleavesColumns(a, b) else { continue }
                    drafts[first].lines = (a.lines + b.lines).sorted {
                        if abs($0.bounds.maxY - $1.bounds.maxY) > 1 { return $0.bounds.maxY > $1.bounds.maxY }
                        return $0.bounds.minX < $1.bounds.minX
                    }
                    drafts.remove(at: second)
                    changed = true
                    break search
                }
            }
        }
        return drafts
    }

    private func draftsStraddle(_ a: LayoutDraft, _ b: LayoutDraft, lines: [LayoutLine], corridors: [ClosedRange<CGFloat>]) -> Bool {
        corridors.contains { corridor in
            let aCrosses = crosses(a.bounds, corridor)
            let bCrosses = crosses(b.bounds, corridor)
            guard aCrosses != bCrosses else { return false }
            let narrow = aCrosses ? b : a
            return narrow.lines.contains { hasRowSibling($0, in: lines) }
        }
    }

    private func interleavesColumns(_ a: LayoutDraft, _ b: LayoutDraft) -> Bool {
        guard a.lines.count >= 3, b.lines.count >= 3 else { return false }
        let shared = verticalOverlap(a.bounds, b.bounds)
        return shared >= 0.5 * min(a.bounds.height, b.bounds.height) && horizontalOverlap(a.bounds, b.bounds) < 0.9 * min(a.bounds.width, b.bounds.width)
    }

    private func splitAtIndents(_ draft: LayoutDraft) -> [LayoutDraft] {
        guard draft.preset == nil, draft.lines.count >= 2 else { return [draft] }
        let title = draft.lines[0]
        let letters = title.text.filter(\.isLetter)
        let capitals = letters.count >= 4 && letters.allSatisfy(\.isUppercase) && title.bounds.width < 0.7 * draft.bounds.width
        if capitals, draft.lines[1].text.contains(where: \.isLowercase) {
            let rest = LayoutDraft(lines: Array(draft.lines.dropFirst()), preset: nil)
            return [LayoutDraft(lines: [title], preset: nil)] + splitAtIndents(rest)
        }
        let lines = draft.lines
        for (upper, lower) in zip(lines, lines.dropFirst()) {
            if verticalOverlap(upper.bounds, lower.bounds) >= 0.5 * min(upper.bounds.height, lower.bounds.height) { return [draft] }
        }
        let leftEdge = lines.map(\.bounds.minX).min() ?? 0
        let height = draft.lineHeight
        let offsets = lines.map { $0.bounds.minX - leftEdge }
        let indentRange = (0.8 * height)...(4 * height)
        var starts: Set<Int> = []
        let indented = lines.indices.dropFirst().filter { indentRange.contains(offsets[$0]) }
        let hanging = offsets.filter { $0 >= 2 }
        let hangingSpread = (hanging.max() ?? 0) - (hanging.min() ?? 0)
        if Double(indented.count) <= 0.35 * Double(lines.count) {
            starts = Set(indented)
        } else if lines.count >= 3, offsets[0] < 2, hangingSpread <= 3, indentRange.contains(hanging.first ?? 0) {
            starts = Set(lines.indices.dropFirst().filter { offsets[$0] < 2 })
        }
        guard !starts.isEmpty else { return [draft] }
        var result: [LayoutDraft] = []
        var current: [LayoutLine] = []
        for (index, line) in lines.enumerated() {
            if starts.contains(index), !current.isEmpty {
                result.append(LayoutDraft(lines: current, preset: nil))
                current = []
            }
            current.append(line)
        }
        if !current.isEmpty { result.append(LayoutDraft(lines: current, preset: nil)) }
        return result
    }

    func gutters(in drafts: [LayoutDraft]) -> [CGFloat] {
        let content = drafts.reduce(CGRect.null) { $0.union($1.bounds) }
        guard !content.isNull, content.width > 100 else { return [] }
        let narrowLines = drafts
            .filter { $0.preset == nil && $0.bounds.width < 0.72 * content.width }
            .flatMap(\.lines)
        let origin = Int(content.minX.rounded(.down))
        let count = Int(content.width.rounded(.up)) + 1
        var coverage = [CGFloat](repeating: 0, count: count)
        for line in narrowLines {
            let start = max(0, Int(line.bounds.minX.rounded(.down)) - origin)
            let end = min(count - 1, Int(line.bounds.maxX.rounded(.up)) - origin)
            guard start <= end else { continue }
            for x in start...end { coverage[x] += line.bounds.height }
        }
        let peak = coverage.max() ?? 0
        let total = narrowLines.reduce(CGFloat(0)) { $0 + $1.bounds.height }
        guard peak > 0, total > 0 else { return [] }
        var result: [CGFloat] = []
        var runStart: Int?
        for x in 0...count {
            let low = x < count && coverage[x] <= 0.12 * peak
            if low, runStart == nil { runStart = x }
            guard !low, let start = runStart else { continue }
            runStart = nil
            let minX = CGFloat(origin + start)
            let maxX = CGFloat(origin + x - 1)
            guard maxX - minX >= 5 else { continue }
            guard minX > content.minX + 0.15 * content.width, maxX < content.maxX - 0.15 * content.width else { continue }
            let middle = (minX + maxX) / 2
            let leftMass = narrowLines.filter { $0.bounds.midX < middle }.reduce(CGFloat(0)) { $0 + $1.bounds.height }
            let rightMass = total - leftMass
            if leftMass >= 0.15 * total, rightMass >= 0.15 * total { result.append(middle) }
        }
        return result
    }

    private func order(_ drafts: [LayoutDraft]) -> [LayoutDraft] {
        let gutters = gutters(in: drafts)
        func spans(_ draft: LayoutDraft) -> Bool {
            gutters.contains { draft.bounds.minX < $0 - 25 && draft.bounds.maxX > $0 + 25 }
        }
        func column(_ draft: LayoutDraft) -> Int {
            gutters.filter { $0 <= draft.bounds.midX }.count
        }
        func readingOrder(_ a: LayoutDraft, _ b: LayoutDraft) -> Bool {
            let columnA = column(a)
            let columnB = column(b)
            if columnA != columnB { return columnA < columnB }
            if abs(a.bounds.maxY - b.bounds.maxY) > 2 { return a.bounds.maxY > b.bounds.maxY }
            return a.bounds.minX < b.bounds.minX
        }
        func typicalSize(_ group: [LayoutDraft]) -> CGFloat {
            let sizes = group.flatMap(\.lines).map(\.fontSize).sorted()
            return sizes.isEmpty ? 0 : sizes[sizes.count / 2]
        }
        func arranged(_ group: [LayoutDraft]) -> [LayoutDraft] {
            let sorted = group.sorted(by: readingOrder)
            guard gutters.count == 1 else { return sorted }
            let side = sorted.filter { column($0) == 0 }
            let main = sorted.filter { column($0) == 1 }
            let sideBounds = side.reduce(CGRect.null) { $0.union($1.bounds) }
            let mainBounds = main.reduce(CGRect.null) { $0.union($1.bounds) }
            guard side.count >= 4, !main.isEmpty, sideBounds.width < 0.5 * mainBounds.width else { return sorted }
            guard typicalSize(side) < typicalSize(main) - 0.4 else { return sorted }
            let beside = main.filter { $0.bounds.maxY > sideBounds.minY }
            let below = main.filter { $0.bounds.maxY <= sideBounds.minY }
            return beside.isEmpty ? sorted : beside + side + below
        }
        let spanning = drafts.filter(spans).sorted { $0.bounds.maxY > $1.bounds.maxY }
        var remaining = drafts.filter { !spans($0) }
        var result: [LayoutDraft] = []
        for wide in spanning {
            let above = remaining.filter { $0.bounds.midY > wide.bounds.midY }
            remaining.removeAll { $0.bounds.midY > wide.bounds.midY }
            result += arranged(above)
            result.append(wide)
        }
        result += arranged(remaining)
        return result
    }
}
