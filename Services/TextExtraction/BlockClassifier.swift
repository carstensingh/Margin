// Assigns a kind and joined text to ordered layout drafts and folds table rows into table blocks.
import CoreGraphics
import Foundation

struct BlockClassifier: Sendable {
    var sizesAreExact: Bool

    private static let sectionNames: Set<String> = [
        "abstract", "introduction", "background", "methods", "materials and methods", "results", "discussion",
        "conclusion", "conclusions", "references", "acknowledgments", "acknowledgements", "keywords", "summary",
        "data availability statement", "conflict of interest", "author contributions", "funding", "orcid",
        "supplementary material", "supplementary materials"
    ]

    func classify(_ drafts: [LayoutDraft], pageSize: CGSize) -> [TextBlock] {
        let bodySize = bodyFontSize(drafts)
        var blocks: [TextBlock] = []
        for (position, draft) in drafts.enumerated() {
            if let preset = draft.preset {
                blocks.append(preset)
                continue
            }
            let following = drafts.indices.contains(position + 1) ? drafts[position + 1] : nil
            let kind = kind(of: draft, next: following, among: drafts, bodySize: bodySize, pageSize: pageSize)
            let flowed = kind == .table ? rowText(draft.lines) : flowText(draft.lines)
            let text = kind == .caption ? closedCaptionLabel(flowed) : flowed
            guard !text.isEmpty else { continue }
            blocks.append(TextBlock(text: text, kind: kind, bounds: draft.bounds, order: 0))
        }
        blocks = absorbTables(mergeEquationParts(blocks))
        blocks = absorbSpanningTables(demoteRunningHeads(blocks, pageSize: pageSize), pageSize: pageSize)
        return blocks.enumerated().map { index, block in
            TextBlock(text: block.text, kind: block.kind, bounds: block.bounds, order: index)
        }
    }

    private func bodyFontSize(_ drafts: [LayoutDraft]) -> CGFloat {
        var weight: [Int: Int] = [:]
        for line in drafts.flatMap(\.lines) {
            weight[Int((line.fontSize * 2).rounded()), default: 0] += line.text.count
        }
        guard let key = weight.max(by: { $0.value < $1.value })?.key else { return 0 }
        return CGFloat(key) / 2
    }

    private func flowText(_ lines: [LayoutLine]) -> String {
        var text = ""
        for line in lines {
            let piece = line.text.trimmingCharacters(in: .whitespaces)
            guard !piece.isEmpty else { continue }
            if text.isEmpty {
                text = piece
            } else if text.hasSuffix("-"), let first = piece.first, first.isLowercase, text.dropLast().last?.isLetter == true {
                text.removeLast()
                text += piece
            } else {
                text += " " + piece
            }
        }
        return text
    }

    private func rowText(_ lines: [LayoutLine]) -> String {
        var rows: [[LayoutLine]] = []
        for line in lines {
            if let last = rows.last?.first, abs(last.bounds.midY - line.bounds.midY) <= 0.5 * min(last.bounds.height, line.bounds.height) {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
        return rows
            .map { $0.sorted { $0.bounds.minX < $1.bounds.minX }.map(\.text).joined(separator: "\t") }
            .joined(separator: "\n")
    }

    func captionLabel(_ text: String) -> ReferenceKind? {
        let pattern = #/^\s*(?<word>F\s?I\s?G\s?U\s?R\s?E|F\s?I\s?G\s?\.|T\s?A\s?B\s?L\s?E|S\s?C\s?H\s?E\s?M\s?E)\s*S?\d*\s*(\d+|[IVXL]+)\b(?<rest>.?)/#
            .ignoresCase()
        guard let match = text.prefix(40).firstMatch(of: pattern) else { return nil }
        let word = match.output.word.filter { !$0.isWhitespace }
        let spaced = match.output.word.contains(" ")
        let upper = word == word.uppercased()
        let punctuated = [".", ":", "|", ""].contains(String(match.output.rest))
        let following = text.prefix(40)[match.range.upperBound...].first
        let titled = match.output.rest == " " && following?.isUppercase == true
        guard spaced || upper || punctuated || titled || word.lowercased().hasPrefix("fig.") else { return nil }
        return word.lowercased().hasPrefix("t") ? .table : .figure
    }

    func closedCaptionLabel(_ text: String) -> String {
        let pattern = #/^\s*(?<word>F\s?I\s?G\s?U\s?R\s?E|T\s?A\s?B\s?L\s?E)(?<rest>\s*S?\d)/#.ignoresCase()
        guard let match = text.prefix(40).firstMatch(of: pattern), match.output.word.contains(where: \.isWhitespace) else { return text }
        let label = match.output.word.lowercased().hasPrefix("t") ? "Table" : "Figure"
        let rest = match.output.rest.trimmingCharacters(in: .whitespaces)
        return label + " " + rest + text[match.range.upperBound...]
    }

    private func tokens(_ text: String) -> [Substring] {
        text.split(whereSeparator: \.isWhitespace)
    }

    private func wordRatio(_ text: String) -> Double {
        let all = tokens(text)
        guard !all.isEmpty else { return 0 }
        let words = all.filter { token in
            let letters = token.filter(\.isLetter)
            return letters.count >= 3 && letters.count >= token.count - 2 && letters.allSatisfy(\.isASCII)
        }
        return Double(words.count) / Double(all.count)
    }

    private func digitRatio(_ text: String) -> Double {
        let visible = text.filter { !$0.isWhitespace }
        guard !visible.isEmpty else { return 0 }
        return Double(visible.filter(\.isNumber).count) / Double(visible.count)
    }

    private func isEquation(_ text: String, rows: Int) -> Bool {
        guard rows <= 5, text.count <= 260 else { return false }
        let symbols = "=∝∑∫≤≥≈≠±×⊗∈→⟩〉∣∂√∞≡⊂∏"
        guard text.contains(where: { symbols.contains($0) }) else { return false }
        let numbered = text.firstMatch(of: #/\(\d+(\.\d+)*[a-z]?\)\s*$/#) != nil
        let ratio = wordRatio(text)
        return ratio < 0.25 || (numbered && ratio < 0.5)
    }

    private func isHeading(_ text: String, draft: LayoutDraft, bodySize: CGFloat) -> Bool {
        guard draft.lines.count <= 4, text.count <= 130, text.count >= 3 else { return false }
        guard !text.hasSuffix("."), !text.hasSuffix(","), !text.hasSuffix(";") else { return false }
        let letters = text.filter(\.isLetter).count
        guard Double(letters) >= 0.5 * Double(text.filter { !$0.isWhitespace }.count) else { return false }
        let larger = sizesAreExact ? draft.fontSize >= bodySize + 0.9 : draft.fontSize >= 1.35 * bodySize
        if larger, draft.lines.count <= 3 || draft.fontSize >= 1.5 * bodySize { return true }
        guard draft.lines.count <= 3 else { return false }
        let capitals = letters >= 4 && text.filter(\.isLetter).allSatisfy(\.isUppercase)
        if capitals, draft.lines.count == 1, tokens(text).count <= 12, digitRatio(text) < 0.2 { return true }
        let numbered = text.firstMatch(of: #/^\d+(\.\d+)*\.?\s*[|.]?\s+\p{Lu}/#) != nil
        if numbered, tokens(text).count <= 14, draft.lines.count <= 2 { return true }
        let roman = text.firstMatch(of: #/^[IVX]+\.\s+\p{Lu}/#) != nil
        if roman, tokens(text).count <= 10, draft.lines.count == 1 { return true }
        let name = text.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
        let spacedOut = text.wholeMatch(of: #/(\p{Lu}\s)+\p{Lu}/#) != nil
        return Self.sectionNames.contains(spacedOut ? name.filter { !$0.isWhitespace } : name)
    }

    private func isRunInHeading(_ text: String, draft: LayoutDraft, next: LayoutDraft?) -> Bool {
        guard draft.lines.count == 1, let next, next.preset == nil, next.lines.count >= 2 else { return false }
        guard let first = text.first, first.isUppercase, tokens(text).count <= 6, wordRatio(text) >= 0.6 else { return false }
        guard let last = text.last, !".,;:)".contains(last) else { return false }
        let gap = draft.bounds.minY - next.bounds.maxY
        let aligned = abs(draft.bounds.minX - next.bounds.minX) <= 1.5 * draft.lineHeight
        return aligned && gap >= -2 && gap <= 2 * draft.lineHeight && draft.bounds.width < 0.7 * next.bounds.width
    }

    private func isColumnFoot(_ draft: LayoutDraft, among drafts: [LayoutDraft], bodySize: CGFloat) -> Bool {
        !drafts.contains { other in
            other.preset == nil && other.lines.count >= 2 && other.fontSize >= bodySize - 0.4
                && other.bounds.maxY <= draft.bounds.minY && other.bounds.width >= 0.5 * draft.bounds.width
                && min(other.bounds.maxX, draft.bounds.maxX) - max(other.bounds.minX, draft.bounds.minX) > 0
        }
    }

    private func kind(of draft: LayoutDraft, next: LayoutDraft?, among drafts: [LayoutDraft], bodySize: CGFloat, pageSize: CGSize) -> BlockKind {
        let text = flowText(draft.lines)
        let bounds = draft.bounds
        let rows = Set(draft.lines.map { Int($0.bounds.midY.rounded()) }).count
        guard text.contains(where: { $0.isLetter || $0.isNumber }) else { return .other }
        if captionLabel(text) != nil { return .caption }
        let inMargin = bounds.minY > 0.93 * pageSize.height || bounds.maxY < 0.07 * pageSize.height
        if inMargin, draft.lines.count <= 2, text.count < 140 { return .other }
        if draft.lines.count <= 2, bounds.height > 3 * bounds.width { return .other }
        if draft.isDisplayMath || isEquation(text, rows: rows) { return .equation }
        if isHeading(text, draft: draft, bodySize: bodySize) || isRunInHeading(text, draft: draft, next: next) { return .heading }
        let small = sizesAreExact ? draft.fontSize <= bodySize - 0.8 : draft.fontSize <= 0.75 * bodySize
        let marked = text.firstMatch(of: #/^(\d{1,2}|[*†‡§¶])\s?\S/#) != nil
        let low = bounds.maxY < 0.4 * pageSize.height
            || (sizesAreExact && draft.lines.count <= 6 && bounds.maxY < 0.6 * pageSize.height && isColumnFoot(draft, among: drafts, bodySize: bodySize))
        if small, marked, low, wordRatio(text) >= 0.4 { return .footnote }
        if draft.lines.count >= 3 {
            let tabular = draft.lines.filter { line in
                let numeric = digitRatio(line.text) >= 0.25 && (line.cells >= 2 || wordRatio(line.text) < 0.34)
                return numeric || line.cells >= 3
            }
            if Double(tabular.count) >= 0.6 * Double(draft.lines.count), wordRatio(text) < 0.6 { return .table }
        }
        if text.count < 3 || (text.count < 12 && wordRatio(text) == 0) { return .other }
        return .paragraph
    }

    private func mergeEquationParts(_ blocks: [TextBlock]) -> [TextBlock] {
        var result: [TextBlock] = []
        for block in blocks {
            guard let last = result.last else {
                result.append(block)
                continue
            }
            let fragment = { (candidate: TextBlock) in candidate.kind == .other && candidate.text.count < 12 }
            let mathPair = (last.kind == .equation && (block.kind == .equation || fragment(block)))
                || (fragment(last) && block.kind == .equation)
            if mathPair, last.bounds.insetBy(dx: -8, dy: -6).intersects(block.bounds) {
                let ordered = last.bounds.minX <= block.bounds.minX ? [last, block] : [block, last]
                let text = ordered.map(\.text).joined(separator: " ")
                result[result.count - 1] = TextBlock(text: text, kind: .equation, bounds: last.bounds.union(block.bounds), order: 0)
            } else {
                result.append(block)
            }
        }
        return result
    }

    private func absorbTables(_ blocks: [TextBlock]) -> [TextBlock] {
        var result: [TextBlock] = []
        var index = 0
        while index < blocks.count {
            let block = blocks[index]
            result.append(block)
            index += 1
            guard block.kind == .caption, captionLabel(block.text) == .table else { continue }
            var rows: [TextBlock] = []
            var region = block.bounds
            while index < blocks.count {
                let next = blocks[index]
                let below = next.bounds.maxY <= block.bounds.minY + 4
                let beside = min(next.bounds.maxX, region.maxX) - max(next.bounds.minX, region.minX) > 0
                let prose = next.text.count >= 150 && wordRatio(next.text) >= 0.6 && digitRatio(next.text) < 0.1
                let eligible = [.paragraph, .table, .other, .footnote, .equation].contains(next.kind)
                guard below, beside, eligible, !prose else { break }
                rows.append(next)
                region = region.union(next.bounds)
                index += 1
            }
            guard !rows.isEmpty else { continue }
            let text = rows.map(\.text).joined(separator: "\n")
            let bounds = rows.reduce(CGRect.null) { $0.union($1.bounds) }
            result.append(TextBlock(text: text, kind: .table, bounds: bounds, order: 0))
        }
        return result
    }

    private func demoteRunningHeads(_ blocks: [TextBlock], pageSize: CGSize) -> [TextBlock] {
        let band = 0.12 * pageSize.height
        func atEdge(_ block: TextBlock) -> Bool {
            block.bounds.minY > pageSize.height - band || block.bounds.maxY < band
        }
        let numbers = blocks.filter { atEdge($0) && $0.text.wholeMatch(of: #/\d{1,4}/#) != nil }
        return blocks.map { block in
            guard block.kind == .heading || block.kind == .paragraph, atEdge(block) else { return block }
            guard block.bounds.height < 0.04 * pageSize.height, block.text.count < 140 else { return block }
            let beside = numbers.contains { number in
                let shared = min(number.bounds.maxY, block.bounds.maxY) - max(number.bounds.minY, block.bounds.minY)
                return shared >= 0.5 * min(number.bounds.height, block.bounds.height)
            }
            let letters = block.text.filter(\.isLetter)
            let capitals = letters.count >= 4 && letters.allSatisfy(\.isUppercase)
            let numbered = capitals && block.text.firstMatch(of: #/^\d{1,4}\s+\p{Lu}|\p{Lu}\s+\d{1,4}$/#) != nil
            guard beside || numbered else { return block }
            return TextBlock(text: block.text, kind: .other, bounds: block.bounds, order: block.order)
        }
    }

    private func absorbSpanningTables(_ blocks: [TextBlock], pageSize: CGSize) -> [TextBlock] {
        var result = blocks
        let content = blocks.filter { $0.kind != .other }.reduce(CGRect.null) { $0.union($1.bounds) }
        for caption in blocks where caption.kind == .caption && captionLabel(caption.text) == .table {
            guard let at = result.firstIndex(of: caption) else { continue }
            if result.indices.contains(at + 1), result[at + 1].kind == .table { continue }
            let below = result
                .filter { $0 != caption && $0.bounds.maxY <= caption.bounds.minY + 2 && $0.bounds.minY > 0.08 * pageSize.height }
                .sorted { $0.bounds.maxY > $1.bounds.maxY }
            var rows: [TextBlock] = []
            var floor = caption.bounds.minY
            for block in below {
                guard floor - block.bounds.maxY <= 24 else { break }
                let prose = block.text.count >= 150 && wordRatio(block.text) >= 0.6 && digitRatio(block.text) < 0.1
                guard block.kind != .caption, block.kind != .figure, !prose else { break }
                rows.append(block)
                floor = min(floor, block.bounds.minY)
            }
            let bounds = rows.reduce(CGRect.null) { $0.union($1.bounds) }
            guard rows.count >= 4, bounds.width >= 0.6 * content.width else { continue }
            result.removeAll { $0 == caption || rows.contains($0) }
            let text = rowText(rows.map { LayoutLine(text: $0.text, bounds: $0.bounds, fontSize: 0, pieces: 1, isDisplayMath: false) })
            let table = TextBlock(text: text, kind: .table, bounds: bounds, order: 0)
            let position = (result.lastIndex { $0.bounds.minY >= caption.bounds.maxY - 2 } ?? -1) + 1
            result.insert(contentsOf: [caption, table], at: position)
        }
        return result
    }
}
