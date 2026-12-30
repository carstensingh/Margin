// Closes letterspaced capitals such as "INTRODUC TION" using the page's content-stream glyph runs.
import CoreGraphics
import Foundation

struct LineGeometry: Sendable {
    func closedCapitals(_ text: String, runs: [GlyphRun], size: CGFloat) -> String? {
        guard !runs.isEmpty, size > 0 else { return nil }
        let ordered = runs.sorted { $0.start.x < $1.start.x }
        let gaps = zip(ordered, ordered.dropFirst()).map { $1.start.x - max($0.start.x, $0.endX) }.sorted()
        let letters = text.filter { !$0.isWhitespace }.count
        let spread = 2 * ordered.count >= letters && !gaps.isEmpty
        let limit = spread ? gaps[gaps.count / 2] + 0.2 * size : 0.3 * size
        var joined = ""
        var end: CGFloat?
        for run in ordered {
            if let end, run.start.x - end > limit, !joined.hasSuffix(" "), !run.text.hasPrefix(" ") {
                joined.append(" ")
            }
            joined.append(run.text)
            end = max(run.start.x, run.endX)
        }
        let closed = joined.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let bare = { (value: String) in value.filter { !$0.isWhitespace } }
        guard bare(closed) == bare(text), closed != text, closed.count < text.count else { return nil }
        return closed
    }
}
