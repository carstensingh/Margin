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
                return heading.text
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

    func find(_ anchor: TextAnchor, in text: String) -> (range: Range<String.Index>, exact: Bool)? {
        let hay = normalized(text)
        guard let found = locate(anchor, in: hay), !found.range.isEmpty else { return nil }
        let lower = hay.offsets[found.range.lowerBound]
        let upper = hay.offsets[found.range.upperBound - 1] + 1
        guard
            let start = text.index(text.startIndex, offsetBy: lower, limitedBy: text.endIndex),
            let end = text.index(text.startIndex, offsetBy: upper, limitedBy: text.endIndex)
        else { return nil }
        return (start..<end, found.exact)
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

    func anchor(quoting text: String, on page: PageText) -> TextAnchor {
        let flowed = Self.flowed(page)
        let loose = TextAnchor(quoted: text, before: "", after: "", pageIndex: page.pageIndex)
        guard let range = range(of: loose, in: flowed) else {
            let plain = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return TextAnchor(quoted: plain, before: "", after: "", pageIndex: page.pageIndex)
        }
        return anchor(in: flowed, selected: range, pageIndex: page.pageIndex)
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

    static func isSection(_ block: TextBlock) -> Bool {
        guard block.kind == .heading else { return false }
        let letters = block.text.filter(\.isLetter)
        return letters.count >= 3 && letters.contains(where: \.isLowercase) && block.text.count <= 80
    }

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

    private func locate(_ anchor: TextAnchor, in hay: NormalizedText) -> (range: Range<Int>, exact: Bool)? {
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
            return ((position + lower)..<(position + upper), true)
        }
        if let position = Self.find(quote, in: hay.characters) {
            return (position..<(position + quote.count), false)
        }
        return nil
    }

    private static func find(_ needle: [Character], in hay: [Character]) -> Int? {
        guard let first = needle.first, needle.count <= hay.count else { return nil }
        var index = 0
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
