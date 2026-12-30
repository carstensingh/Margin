// Tells whether a caption text labels a figure or a table, for the reading views.
import Foundation

enum CaptionLabel {
    static func kind(of text: String) -> ReferenceKind? {
        BlockClassifier(sizesAreExact: true).captionLabel(text)
    }

    static func isBare(_ text: String) -> Bool {
        text.count <= 14 && kind(of: text) != nil && text.wholeMatch(of: #/\s*\p{L}[\p{L}\s.]*\s*S?[\dIVXL]+\s*[.:|]?\s*/#) != nil
    }

    static func joiningBodies(_ blocks: [TextBlock]) -> [TextBlock] {
        var ordered = blocks.sorted { $0.order < $1.order }
        var index = 0
        while index < ordered.count {
            let block = ordered[index]
            index += 1
            guard block.kind == .caption, kind(of: block.text) == .figure, isBare(block.text) else { continue }
            let found = ordered.firstIndex { body in
                let drop = block.bounds.minY - body.bounds.maxY
                return body.kind == .paragraph && abs(body.bounds.minX - block.bounds.minX) <= 8 && drop >= -2 && drop <= 2 * block.bounds.height + 8
            }
            guard let found else { continue }
            let body = ordered[found]
            let shift = block.text.count + 1
            let scripts = block.scripts + body.scripts.map { ScriptRun(range: ($0.range.lowerBound + shift)..<($0.range.upperBound + shift), kind: $0.kind) }
            let joined = TextBlock(text: block.text + " " + body.text, kind: .caption, bounds: block.bounds.union(body.bounds), order: block.order, scripts: scripts)
            ordered[index - 1] = joined
            ordered.remove(at: found)
            if found < index { index -= 1 }
        }
        return ordered.enumerated().map { position, block in
            TextBlock(text: block.text, kind: block.kind, bounds: block.bounds, order: position, scripts: block.scripts)
        }
    }
}
