// Finds figure and table mentions in text and styles them as tappable accent links.
import Foundation
import SwiftUI

struct ReferenceMentionDetector: Sendable {
    private let adapter = ReferenceLinkAdapter()

    func mentions(in text: String, pageIndex: Int) -> [(range: Range<String.Index>, mention: ReferenceMention)] {
        let number = #/\d+|[IVXL]+\b/#
        let pattern = #/\b(?<word>Figures?|Figs?\.?|Tables?|FIGURES?|FIGS?\.?|TABLES?)\s*(?<first>\d+|[IVXL]+\b)(?<rest>(?:\s*(?:,|and|&|–|-|to)\s*(?:\d+|[IVXL]+\b))*)/#
        var found: [(range: Range<String.Index>, mention: ReferenceMention)] = []
        for match in text.matches(of: pattern) {
            let kind: ReferenceKind = match.output.word.lowercased().hasPrefix("t") ? .table : .figure
            let name = kind == .table ? "Table " : "Figure "
            let first = match.range.lowerBound..<match.output.first.endIndex
            found.append((first, ReferenceMention(kind: kind, label: name + match.output.first, pageIndex: pageIndex)))
            for other in match.output.rest.matches(of: number) {
                found.append((other.range, ReferenceMention(kind: kind, label: name + other.output, pageIndex: pageIndex)))
            }
        }
        return found
    }

    func attributed(_ text: String, pageIndex: Int) -> AttributedString {
        var result = AttributedString(text)
        for (range, mention) in mentions(in: text, pageIndex: pageIndex) {
            guard
                let lower = AttributedString.Index(range.lowerBound, within: result),
                let upper = AttributedString.Index(range.upperBound, within: result)
            else { continue }
            result[lower..<upper].foregroundColor = ReadingStyle.accent
            result[lower..<upper].underlineStyle = Text.LineStyle(pattern: .solid, color: ReadingStyle.accent.opacity(0.5))
            result[lower..<upper].link = adapter.link(for: mention)
        }
        return result
    }

    func links(in text: String, pageIndex: Int) -> [(range: Range<String.Index>, url: URL)] {
        mentions(in: text, pageIndex: pageIndex).compactMap { found in
            adapter.link(for: found.mention).map { (found.range, $0) }
        }
    }
}
