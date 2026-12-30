// Finds raised and lowered glyph runs and rewrites them in extracted text as superscripts and subscripts.
import CoreGraphics
import Foundation

enum ScriptKind: Sendable, Equatable {
    case base
    case raised
    case lowered
}

enum ScriptText {
    private static let superscripts: [Character: Character] = {
        let plain = Array("0123456789+-−=()abcdefghijklmnoprstuvwxyzABDEGHIJKLMNOPRTUVWβγδθφχ")
        let raised = Array("⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻⁻⁼⁽⁾ᵃᵇᶜᵈᵉᶠᵍʰⁱʲᵏˡᵐⁿᵒᵖʳˢᵗᵘᵛʷˣʸᶻᴬᴮᴰᴱᴳᴴᴵᴶᴷᴸᴹᴺᴼᴾᴿᵀᵁⱽᵂᵝᵞᵟᶿᵠᵡ")
        return Dictionary(uniqueKeysWithValues: zip(plain, raised))
    }()

    private static let subscripts: [Character: Character] = {
        let plain = Array("0123456789+-−=()aehijklmnoprstuvxβγρφχ")
        let lowered = Array("₀₁₂₃₄₅₆₇₈₉₊₋₋₌₍₎ₐₑₕᵢⱼₖₗₘₙₒₚᵣₛₜᵤᵥₓᵦᵧᵨᵩᵪ")
        return Dictionary(uniqueKeysWithValues: zip(plain, lowered))
    }()

    private static let raisedAlready: Set<Character> = ["*", "∗", "′", "″", "†", "‡", "°", "§", "¶"]

    private static let signs: Set<Character> = ["+", "-", "−", "=", "*", "∗", "′", "″", "†", "‡", "°", "∞", "⊥", "⊤", "±"]

    private static let separators: Set<Character> = [",", "."]

    static let raiseMark: Character = "\u{FFF9}"
    static let lowerMark: Character = "\u{FFFA}"
    static let endMark: Character = "\u{FFFB}"

    static func unicodeForm(_ text: String, as kind: ScriptKind) -> String? {
        guard kind != .base, !text.isEmpty else { return text }
        let table = kind == .raised ? superscripts : subscripts
        let mapped = text.compactMap { table[$0] ?? (separators.contains($0) ? $0 : nil) }
        if mapped.count == text.count, text.contains(where: { table[$0] != nil }) { return String(mapped) }
        if kind == .raised, text.allSatisfy({ raisedAlready.contains($0) }) { return text }
        return nil
    }

    static func styled(_ text: String, as kind: ScriptKind) -> String {
        guard kind != .base, !text.isEmpty else { return text }
        if kind == .raised, text.allSatisfy({ raisedAlready.contains($0) }) { return text }
        return String(kind == .raised ? raiseMark : lowerMark) + text + String(endMark)
    }

    static func resolved(_ blocks: [TextBlock]) -> [TextBlock] {
        blocks.map { block in
            guard block.text.contains(where: { $0 == raiseMark || $0 == lowerMark || $0 == endMark }) else { return block }
            var text = ""
            var count = 0
            var runs: [ScriptRun] = []
            var open: (start: Int, kind: ScriptRunKind)?
            func close() {
                if let open, open.start < count { runs.append(ScriptRun(range: open.start..<count, kind: open.kind)) }
            }
            for character in block.text {
                switch character {
                case raiseMark, lowerMark:
                    close()
                    open = (count, character == raiseMark ? .superscript : .subscript)
                case endMark:
                    close()
                    open = nil
                default:
                    text.append(character)
                    count += 1
                }
            }
            close()
            var fixed = block
            fixed.text = text
            fixed.scripts = runs
            return fixed
        }
    }

    private static let accents: Set<Character> = ["ˆ", "˜", "~", "¯", "ˇ", "˙", "¨", "´", "`", "^", "⃗"]

    private static func isLetterLike(_ character: Character) -> Bool {
        if character.isLetter || character.isNumber || character == "∂" || character == "∇" { return true }
        return character.unicodeScalars.contains(where: SymbolFontText.isPrivate)
    }

    private static let rules: Set<Character> = ["─", "_", "―", "—", "⎯", "‾", "¯"]

    static func kinds(of glyphs: PageGlyphs) -> [ScriptKind] {
        let runs = glyphs.runs
        var bars = glyphs.bars
        for run in runs {
            let content = run.text.filter { !$0.isWhitespace }
            guard !content.isEmpty, content.allSatisfy({ rules.contains($0) }) else { continue }
            bars.append(CGRect(x: run.start.x, y: run.start.y - 0.2 * run.size, width: max(0, run.endX - run.start.x), height: 0.6 * run.size))
        }
        struct Anchor {
            var y: CGFloat
            var size: CGFloat
            var trusted: Bool
        }
        var kinds = [ScriptKind](repeating: .base, count: runs.count)
        var anchors = runs.map { run in
            Anchor(y: run.start.y, size: run.size, trusted: run.text.contains(where: isLetterLike))
        }
        let order = runs.indices.sorted { (runs[$0].start.x, $0) < (runs[$1].start.x, $1) }
        var rows: [Int: [Int]] = [:]
        var chains = [Int](repeating: -1, count: runs.count)
        var lengths: [Int: Int] = [:]
        for index in order {
            let run = runs[index]
            guard run.size > 0, run.text.contains(where: { !$0.isWhitespace && !accents.contains($0) }) else { continue }
            let row = Int((run.start.y / 24).rounded(.down))
            var left: Int?
            for key in (row - 1)...(row + 1) {
                for other in (rows[key] ?? []).reversed() {
                    let candidate = runs[other]
                    let reach = max(candidate.size, run.size)
                    guard abs(candidate.start.y - run.start.y) <= 0.9 * reach else { continue }
                    guard candidate.endX <= run.start.x + 0.35 * run.size, run.start.x - candidate.endX <= 0.5 * reach else { continue }
                    if left.map({ runs[$0].endX < candidate.endX }) ?? true { left = other }
                }
            }
            rows[row, default: []].append(index)
            guard let left else { continue }
            let anchor = anchors[left]
            guard run.size <= 0.86 * anchor.size else {
                let level = abs(run.start.y - anchor.y) <= 0.6
                if !anchors[index].trusted, anchor.trusted, level, run.size <= 1.16 * anchor.size { anchors[index] = anchor }
                continue
            }
            guard anchor.trusted else { continue }
            let own = anchors[index]
            anchors[index] = anchor
            let offset = run.start.y - anchor.y
            if offset >= 0.15 * anchor.size, offset <= 0.8 * anchor.size {
                kinds[index] = .raised
            } else if offset <= -0.07 * anchor.size, offset >= -0.3 * anchor.size {
                kinds[index] = .lowered
            } else if kinds[left] != .base, run.size <= 0.86 * runs[left].size {
                kinds[index] = kinds[left]
            } else {
                anchors[index] = own
            }
            if kinds[index] != .base, kinds[left] != .base, run.size <= 0.86 * runs[left].size {
                let inner = run.start.y - runs[left].start.y
                let opposed = kinds[index] == .raised ? inner <= -0.07 * runs[left].size : inner >= 0.15 * runs[left].size
                if opposed { kinds[index] = .base }
            }
            let content = run.text.filter { !$0.isWhitespace }
            let readable = content.contains { $0.isLetter || $0.isNumber } || content.allSatisfy { signs.contains($0) }
            let width = max(1, run.endX - run.start.x)
            let overBar = kinds[index] == .raised && bars.contains { bar in
                let shared = min(bar.maxX, run.endX) - max(bar.minX, run.start.x)
                return shared >= 0.5 * min(width, bar.width) && bar.maxY >= anchor.y - 0.3 * anchor.size && bar.minY <= run.start.y + 0.1 * run.size
            }
            if !readable || overBar { kinds[index] = .base }
            guard kinds[index] != .base else { continue }
            chains[index] = kinds[left] != .base ? chains[left] : index
            lengths[chains[index], default: 0] += run.text.filter { !$0.isWhitespace }.count
        }
        for index in runs.indices where chains[index] >= 0 && (lengths[chains[index]] ?? 0) > 8 {
            kinds[index] = .base
        }
        return kinds
    }

    static func marked(_ fragments: [TextFragment], glyphs: PageGlyphs) -> [TextFragment] {
        let kinds = kinds(of: glyphs)
        guard kinds.contains(where: { $0 != .base }) else { return fragments }
        var members = [[Int]](repeating: [], count: fragments.count)
        var bands: [Int: [Int]] = [:]
        for (position, fragment) in fragments.enumerated() where !fragment.bounds.isNull && fragment.bounds.height < 2000 {
            let low = Int((fragment.bounds.minY / 24).rounded(.down))
            let high = Int((fragment.bounds.maxY / 24).rounded(.down))
            for band in low...max(low, high) { bands[band, default: []].append(position) }
        }
        for (index, run) in glyphs.runs.enumerated() {
            var best: (fragment: Int, distance: CGFloat)?
            for position in bands[Int((run.start.y / 24).rounded(.down))] ?? [] {
                let bounds = fragments[position].bounds
                let middle = (run.start.x + max(run.start.x, run.endX)) / 2
                guard middle >= bounds.minX - 1, middle <= bounds.maxX + 1 else { continue }
                guard run.start.y >= bounds.minY, run.start.y <= bounds.maxY else { continue }
                let distance = abs(run.start.y - (bounds.minY + 0.25 * bounds.height))
                if distance < (best?.distance ?? .infinity) { best = (position, distance) }
            }
            if let best { members[best.fragment].append(index) }
        }
        var result = fragments
        for (position, fragment) in fragments.enumerated() {
            let inside = members[position]
            guard inside.contains(where: { kinds[$0] != .base }) else { continue }
            let ordered = inside.sorted { (glyphs.runs[$0].start.x, $0) < (glyphs.runs[$1].start.x, $1) }
            let stream = ordered.map { (glyphs.runs[$0].text.filter { !$0.isWhitespace }, kinds[$0]) }
            let styled = rewritten(fragment.text, stream: stream)
            if styled != fragment.text { result[position].display = styled }
        }
        return result
    }

    static func display(of fragments: [TextFragment]) -> String? {
        guard fragments.contains(where: { $0.display != nil }) else { return nil }
        return fragments
            .map { ($0.display ?? $0.text).trimmingCharacters(in: .whitespacesAndNewlines) }
            .joined(separator: " ")
            .replacing(#/\s+/#, with: " ")
    }

    static func restyled(_ blocks: [TextBlock], lines: [LayoutLine]) -> [TextBlock] {
        let styled = lines.filter { $0.display != nil }
        guard !styled.isEmpty else { return blocks }
        return blocks.map { block in
            let area = block.bounds.insetBy(dx: -1, dy: -1)
            let inside = styled.filter { area.contains($0.bounds) }.sorted {
                if abs($0.bounds.maxY - $1.bounds.maxY) > 1 { return $0.bounds.maxY > $1.bounds.maxY }
                return $0.bounds.minX < $1.bounds.minX
            }
            guard !inside.isEmpty else { return block }
            var text = block.text
            var cursor = text.startIndex
            for line in inside {
                var plain = line.text.trimmingCharacters(in: .whitespaces)
                var shown = (line.display ?? line.text).trimmingCharacters(in: .whitespaces)
                guard !plain.isEmpty, plain != shown else { continue }
                var range = text.range(of: plain, range: cursor..<text.endIndex) ?? text.range(of: plain)
                if range == nil, plain.hasSuffix("-"), shown.hasSuffix("-") {
                    plain.removeLast()
                    shown.removeLast()
                    range = text.range(of: plain, range: cursor..<text.endIndex)
                }
                guard let range else { continue }
                let offset = text.distance(from: text.startIndex, to: range.lowerBound)
                text.replaceSubrange(range, with: shown)
                cursor = text.index(text.startIndex, offsetBy: offset + shown.count)
            }
            var fixed = block
            fixed.text = text
            return fixed
        }
    }

    static func rewritten(_ text: String, stream: [(String, ScriptKind)]) -> String {
        let characters = Array(text)
        let solid = characters.indices.filter { !characters[$0].isWhitespace }
        var assigned = [ScriptKind](repeating: .base, count: characters.count)
        var cursor = 0
        var found = false
        var skipped = 0
        for (piece, kind) in stream where !piece.isEmpty {
            if kind == .base {
                for character in piece {
                    let match = (0..<4).first { cursor + $0 < solid.count && characters[solid[cursor + $0]] == character }
                    if let match {
                        cursor += match + 1
                        skipped = 0
                    } else {
                        skipped += 1
                    }
                }
                continue
            }
            let wanted = Array(piece)
            let match = (0...min(skipped, 2)).first { offset in
                cursor + offset + wanted.count <= solid.count
                    && wanted.indices.allSatisfy { characters[solid[cursor + offset + $0]] == wanted[$0] }
            }
            guard let match else {
                skipped += wanted.count
                continue
            }
            for position in 0..<wanted.count { assigned[solid[cursor + match + position]] = kind }
            cursor += match + wanted.count
            skipped = 0
            found = true
        }
        guard found else { return text }
        var result = ""
        var index = 0
        while index < characters.count {
            let kind = assigned[index]
            guard kind != .base else {
                result.append(characters[index])
                index += 1
                continue
            }
            var end = index
            while end < characters.count, assigned[end] == kind { end += 1 }
            result += styled(String(characters[index..<end]), as: kind)
            index = end
        }
        return result
    }
}
