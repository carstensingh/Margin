// Builds the attributed paragraph for the selectable text view: type, links, raised markers, script runs.
import UIKit

enum ReflowedParagraphText {
    static func make(
        _ text: String,
        links: [(range: Range<String.Index>, url: URL)],
        raised: [Range<String.Index>],
        scripts: [ScriptRun],
        scale: CGFloat,
        line: CGFloat
    ) -> NSAttributedString {
        let font = ReadingStyle.uiBody(scale: scale)
        let small = ReadingStyle.uiBody(scale: scale * ReadingStyle.scriptScale)
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = line
        style.maximumLineHeight = line
        let lift = max(line - font.lineHeight, 0) / 2
        let accent = UIColor(ReadingStyle.accent)
        let result = NSMutableAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: UIColor(ReadingStyle.inkPrimary),
            .paragraphStyle: style,
            .baselineOffset: lift
        ])
        for link in links {
            result.addAttributes([
                .link: link.url,
                .foregroundColor: accent,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .underlineColor: accent.withAlphaComponent(0.5)
            ], range: NSRange(link.range, in: text))
        }
        let size = ReadingStyle.bodySize * scale
        for range in raised {
            result.addAttributes([.font: small, .baselineOffset: lift + size * ReadingStyle.superscriptRise], range: NSRange(range, in: text))
        }
        var cursor = text.startIndex
        var offset = 0
        for run in scripts.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) where run.range.lowerBound >= offset {
            guard
                let lower = text.index(cursor, offsetBy: run.range.lowerBound - offset, limitedBy: text.endIndex),
                let upper = text.index(lower, offsetBy: run.range.count, limitedBy: text.endIndex)
            else { break }
            let rise = run.kind == .superscript ? ReadingStyle.superscriptRise : ReadingStyle.subscriptDrop
            result.addAttributes([.font: small, .baselineOffset: lift + size * rise], range: NSRange(lower..<upper, in: text))
            cursor = upper
            offset = run.range.upperBound
        }
        return result
    }
}
