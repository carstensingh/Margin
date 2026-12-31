// Builds the attributed paragraph for the selectable text view: type, links, raised markers, script runs.
import UIKit

enum ReflowedParagraphText {
    static func make(
        _ text: String,
        links: [(range: Range<String.Index>, url: URL)],
        raised: [Range<String.Index>],
        scripts: [ScriptRun],
        scale: CGFloat,
        line: CGFloat,
        size base: CGFloat = ReadingStyle.bodySize,
        style textStyle: UIFont.TextStyle = .body,
        color: UIColor = UIColor(ReadingStyle.inkPrimary),
        face: ReadingFace = .charter
    ) -> NSAttributedString {
        let font = ReadingStyle.uiFont(size: base, scale: scale, style: textStyle, face: face)
        let small = ReadingStyle.uiFont(size: base, scale: scale * ReadingStyle.scriptScale, style: textStyle, face: face)
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = line
        style.maximumLineHeight = line
        let accent = UIColor(ReadingStyle.accent)
        let result = NSMutableAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: style
        ])
        for link in links {
            result.addAttributes([
                .link: link.url,
                .foregroundColor: accent,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .underlineColor: accent.withAlphaComponent(0.5)
            ], range: NSRange(link.range, in: text))
        }
        let size = base * scale
        for range in raised {
            result.addAttributes([.font: small, .baselineOffset: size * ReadingStyle.superscriptRise], range: NSRange(range, in: text))
        }
        var cursor = text.startIndex
        var offset = 0
        for run in scripts.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) where run.range.lowerBound >= offset {
            guard
                let lower = text.index(cursor, offsetBy: run.range.lowerBound - offset, limitedBy: text.endIndex),
                let upper = text.index(lower, offsetBy: run.range.count, limitedBy: text.endIndex)
            else { break }
            let rise = run.kind == .superscript ? ReadingStyle.superscriptRise : ReadingStyle.subscriptDrop
            result.addAttributes([.font: small, .baselineOffset: size * rise], range: NSRange(lower..<upper, in: text))
            cursor = upper
            offset = run.range.upperBound
        }
        return result
    }

    static func lift(of text: NSAttributedString) -> CGFloat {
        guard text.length > 0 else { return 0 }
        let attributes = text.attributes(at: 0, effectiveRange: nil)
        guard let style = attributes[.paragraphStyle] as? NSParagraphStyle, let font = attributes[.font] as? UIFont else { return 0 }
        return max(style.minimumLineHeight - font.lineHeight, 0) / 2
    }
}
