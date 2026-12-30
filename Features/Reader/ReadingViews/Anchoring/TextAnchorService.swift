// Anchor service per decision A: normalized exact match, then quote only, then page only.
import Foundation

struct NormalizedText: Sendable, Equatable {
    var characters: [Character] = []
    var offsets: [Int] = []

    var text: String {
        String(characters)
    }
}

struct TextAnchorService: TextAnchoring {
    private static let ligatures: [Character: String] = [
        "\u{FB00}": "ff", "\u{FB01}": "fi", "\u{FB02}": "fl", "\u{FB03}": "ffi", "\u{FB04}": "ffl", "\u{FB05}": "st", "\u{FB06}": "st"
    ]

    private static let folded: [Character: Character] = [
        "\u{2018}": "'", "\u{2019}": "'", "\u{201C}": "\"", "\u{201D}": "\"",
        "\u{2010}": "-", "\u{2011}": "-", "\u{2013}": "-", "\u{2014}": "-", "\u{2212}": "-"
    ]

    private static let breakingHyphens: Set<Character> = ["-", "\u{2010}", "\u{00AD}"]

    func normalized(_ text: String) -> NormalizedText {
        let source = Array(text)
        var result = NormalizedText()
        var index = 0
        var space: Int?
        while index < source.count {
            let character = source[index]
            if Self.breakingHyphens.contains(character) {
                var next = index + 1
                while next < source.count, source[next] == " " || source[next] == "\t" { next += 1 }
                if next < source.count, source[next].isNewline {
                    while next < source.count, source[next].isWhitespace { next += 1 }
                    index = next
                    continue
                }
                if character == "\u{00AD}" {
                    index += 1
                    continue
                }
            }
            if character.isWhitespace {
                if space == nil, !result.characters.isEmpty { space = index }
                index += 1
                continue
            }
            if let space {
                result.characters.append(" ")
                result.offsets.append(space)
            }
            space = nil
            let expanded = Self.ligatures[character] ?? String(Self.folded[character] ?? character).lowercased()
            for piece in expanded {
                result.characters.append(piece)
                result.offsets.append(index)
            }
            index += 1
        }
        return result
    }

    func normalize(_ text: String) -> String {
        normalized(text).text
    }

    func resolve(_ anchor: TextAnchor, in page: PageText) -> AnchorResolution {
        guard let found = locate(anchor, in: normalized(Self.pageString(page).text)) else { return .pageOnly }
        return found.exact ? .exact(found.range) : .quoteOnly(found.range)
    }

    func section(for anchor: TextAnchor, pages: [PageText]) -> String? {
        let earlier = pages.filter { $0.pageIndex <= anchor.pageIndex }.sorted { $0.pageIndex > $1.pageIndex }
        for page in earlier {
            let blocks = Self.readable(page)
            var limit = blocks.count
            if page.pageIndex == anchor.pageIndex {
                limit = blockIndex(of: anchor, in: page).map { $0 + 1 } ?? 0
            }
            if let heading = blocks.prefix(limit).last(where: Self.isSection) {
                return Self.sectionLabel(heading.text)
            }
        }
        return nil
    }

    func blockIndex(of anchor: TextAnchor, in page: PageText) -> Int? {
        let joined = Self.pageString(page)
        let hay = normalized(joined.text)
        guard let found = locate(anchor, in: hay), found.range.lowerBound < hay.offsets.count else { return nil }
        let offset = hay.offsets[found.range.lowerBound]
        return joined.starts.lastIndex { $0 <= offset }
    }

    func range(of anchor: TextAnchor, in text: String) -> Range<String.Index>? {
        find(anchor, in: text)?.range
    }

    func find(_ anchor: TextAnchor, in text: String) -> (range: Range<String.Index>, exact: Bool, score: Int)? {
        let hay = normalized(text)
        guard let found = locate(anchor, in: hay), !found.range.isEmpty else { return nil }
        let lower = hay.offsets[found.range.lowerBound]
        let upper = hay.offsets[found.range.upperBound - 1] + 1
        guard
            let start = text.index(text.startIndex, offsetBy: lower, limitedBy: text.endIndex),
            let end = text.index(text.startIndex, offsetBy: upper, limitedBy: text.endIndex)
        else { return nil }
        return (start..<end, found.exact, found.score)
    }

    func matches(_ anchor: TextAnchor, text: String) -> Bool {
        range(of: anchor, in: text) != nil
    }

    func anchor(in text: String, selected: Range<String.Index>, pageIndex: Int, words: Int = 10) -> TextAnchor {
        TextAnchor(
            quoted: String(text[selected]),
            before: Self.lastWords(text[..<selected.lowerBound], words),
            after: Self.firstWords(text[selected.upperBound...], words),
            pageIndex: pageIndex
        )
    }

    func anchor(quoting text: String, before: String = "", after: String = "", on page: PageText) -> TextAnchor {
        let flowed = Self.flowed(page)
        let loose = TextAnchor(quoted: text, before: before, after: after, pageIndex: page.pageIndex)
        guard let range = range(of: loose, in: flowed) else {
            let plain = normalized(text).characters.isEmpty ? "" : Self.unwrapped(text)
            return TextAnchor(quoted: plain, before: "", after: "", pageIndex: page.pageIndex)
        }
        return anchor(in: flowed, selected: range, pageIndex: page.pageIndex)
    }

    static func unwrapped(_ text: String) -> String {
        var result = ""
        for line in text.split(whereSeparator: \.isNewline) {
            let words = line.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard !words.isEmpty else { continue }
            if result.hasSuffix("-") {
                result.removeLast()
            } else if !result.isEmpty {
                result += " "
            }
            result += words
        }
        return result
    }

    static func flowed(_ page: PageText) -> String {
        var text = ""
        for block in readable(page) {
            if text.hasSuffix("-") {
                text.removeLast()
            } else if !text.isEmpty {
                text += " "
            }
            text += block.text
        }
        return text
    }

    func anchor(forStartOf text: String, pageIndex: Int, words: Int = 10) -> TextAnchor {
        let start = text.firstIndex { !$0.isWhitespace } ?? text.endIndex
        let quoted = Self.firstWords(text[start...], words)
        let end = text.index(start, offsetBy: quoted.count)
        return TextAnchor(quoted: quoted, before: "", after: Self.firstWords(text[end...], words), pageIndex: pageIndex)
    }

    func anchor(at offset: Int, in text: String, pageIndex: Int, words: Int = 10) -> TextAnchor {
        guard offset > 0, var start = text.index(text.startIndex, offsetBy: offset, limitedBy: text.endIndex), start < text.endIndex else {
            return anchor(forStartOf: text, pageIndex: pageIndex, words: words)
        }
        while start > text.startIndex, !text[text.index(before: start)].isWhitespace {
            start = text.index(before: start)
        }
        guard start > text.startIndex else { return anchor(forStartOf: text, pageIndex: pageIndex, words: words) }
        let quoted = Self.firstWords(text[start...], words)
        let end = text.index(start, offsetBy: quoted.count)
        return TextAnchor(
            quoted: quoted,
            before: Self.lastWords(text[..<start], words),
            after: Self.firstWords(text[end...], words),
            pageIndex: pageIndex
        )
    }

    func split(_ anchor: TextAnchor, across first: String, and second: String) -> (head: TextAnchor, tail: TextAnchor)? {
        let words = anchor.quoted.split(whereSeparator: \.isWhitespace)
        guard words.count >= 4, range(of: anchor, in: first) == nil else { return nil }
        for count in stride(from: words.count - 2, through: 2, by: -1) {
            let head = TextAnchor(quoted: words[..<count].joined(separator: " "), before: anchor.before, after: "", pageIndex: anchor.pageIndex)
            guard range(of: head, in: first) != nil else { continue }
            let tail = TextAnchor(quoted: words[count...].joined(separator: " "), before: "", after: anchor.after, pageIndex: anchor.pageIndex + 1)
            if range(of: tail, in: second) != nil { return (head, tail) }
        }
        return nil
    }

    func estimatedRects(of anchor: TextAnchor, in page: PageText, lineHeight: CGFloat = 12) -> [CGRect] {
        let joined = Self.pageString(page)
        guard let found = range(of: anchor, in: joined.text) else { return [] }
        let lower = joined.text.distance(from: joined.text.startIndex, to: found.lowerBound)
        let upper = joined.text.distance(from: joined.text.startIndex, to: found.upperBound)
        var rects: [CGRect] = []
        for (block, start) in zip(Self.readable(page), joined.starts) {
            let count = block.text.count
            let from = max(lower, start) - start
            let to = min(upper, start + count) - start
            guard count > 0, from < to else { continue }
            let lines = max((block.bounds.height / lineHeight).rounded(), 1)
            let top = (CGFloat(from) / CGFloat(count) * lines).rounded(.down)
            let bottom = (CGFloat(to) / CGFloat(count) * lines).rounded(.up)
            let step = block.bounds.height / lines
            rects.append(CGRect(x: block.bounds.minX, y: block.bounds.maxY - bottom * step, width: block.bounds.width, height: (bottom - top) * step))
        }
        return rects
    }

    func offset(of anchor: TextAnchor, in text: String) -> Int? {
        range(of: anchor, in: text).map { text.distance(from: text.startIndex, to: $0.lowerBound) }
    }

    static func sectionLabel(_ heading: String) -> String {
        heading.replacing(#/\s*[|\u{2223}\u{2502}\u{FF5C}]\s*/#, with: " ").trimmingCharacters(in: .whitespaces)
    }

    static func isSection(_ block: TextBlock) -> Bool {
        guard block.kind == .heading else { return false }
        guard block.text.filter(\.isLetter).count >= 3, block.text.count <= 80 else { return false }
        let words = block.text.lowercased().split { !$0.isLetter }.joined(separator: " ")
        return !journalLabels.contains(words)
    }

    private static let journalLabels: Set<String> = [
        "open access", "original research", "original article", "original paper", "research article", "research paper",
        "review", "review article", "article", "letter", "short communication", "brief report", "full paper", "communication"
    ]

    static func readable(_ page: PageText) -> [TextBlock] {
        page.blocks.filter { $0.kind != .other && !$0.text.isEmpty }.sorted { $0.order < $1.order }
    }

    private static func pageString(_ page: PageText) -> (text: String, starts: [Int]) {
        var text = ""
        var starts: [Int] = []
        var count = 0
        for block in readable(page) {
            if !text.isEmpty {
                text += "\n"
                count += 1
            }
            starts.append(count)
            text += block.text
            count += block.text.count
        }
        return (text, starts)
    }

    private func locate(_ anchor: TextAnchor, in hay: NormalizedText) -> (range: Range<Int>, exact: Bool, score: Int)? {
        let quote = normalized(anchor.quoted).characters
        guard !quote.isEmpty else { return nil }
        let whole = normalized(anchor.before + anchor.quoted + anchor.after)
        let start = anchor.before.count
        let end = start + anchor.quoted.count
        var lower = whole.offsets.firstIndex { $0 >= start } ?? whole.characters.count
        var upper = whole.offsets.firstIndex { $0 >= end } ?? whole.characters.count
        while lower < upper, whole.characters[lower] == " " { lower += 1 }
        while upper > lower, whole.characters[upper - 1] == " " { upper -= 1 }
        if lower < upper, let position = Self.find(whole.characters, in: hay.characters) {
            return ((position + lower)..<(position + upper), true, Int.max)
        }
        let before = normalized(anchor.before).characters
        let after = normalized(anchor.after).characters
        var best: (position: Int, score: Int)?
        var from = 0
        while let position = Self.find(quote, in: hay.characters, from: from) {
            let score = Self.shared(hay.characters[..<position].reversed(), before.reversed())
                + Self.shared(hay.characters[(position + quote.count)...], after)
            if score > (best?.score ?? -1) { best = (position, score) }
            from = position + 1
        }
        return best.map { ($0.position..<($0.position + quote.count), false, $0.score) }
    }

    private static func shared(_ first: some Sequence<Character>, _ second: some Sequence<Character>) -> Int {
        var count = 0
        for (one, other) in zip(first.drop { $0 == " " }, second.drop { $0 == " " }) {
            guard one == other else { break }
            count += 1
        }
        return count
    }

    private static func find(_ needle: [Character], in hay: [Character], from: Int = 0) -> Int? {
        guard let first = needle.first, needle.count <= hay.count else { return nil }
        var index = from
        let last = hay.count - needle.count
        while index <= last {
            if hay[index] == first, hay[index..<(index + needle.count)].elementsEqual(needle) { return index }
            index += 1
        }
        return nil
    }

    private static func lastWords(_ text: Substring, _ count: Int) -> String {
        var seen = 0
        var inWord = false
        var index = text.endIndex
        while index > text.startIndex {
            let previous = text.index(before: index)
            if text[previous].isWhitespace {
                if inWord {
                    seen += 1
                    inWord = false
                    if seen == count { return String(text[index...]) }
                }
            } else {
                inWord = true
            }
            index = previous
        }
        return String(text)
    }

    private static func firstWords(_ text: Substring, _ count: Int) -> String {
        var seen = 0
        var inWord = false
        var index = text.startIndex
        while index < text.endIndex {
            if text[index].isWhitespace {
                if inWord {
                    seen += 1
                    inWord = false
                    if seen == count { return String(text[..<index]) }
                }
            } else {
                inWord = true
            }
            index = text.index(after: index)
        }
        return String(text)
    }
}
