// Value types for extracted page text, text anchors and reading positions shared across seams.
import CoreGraphics
import Foundation

struct TextAnchor: Sendable, Hashable, Codable {
    var quoted: String
    var before: String
    var after: String
    var pageIndex: Int
}

struct ReadingPosition: Sendable, Hashable, Codable {
    var pageIndex: Int
    var anchor: TextAnchor?
    var mode: ReadingMode
}

enum TextSource: String, Sendable, Codable {
    case pdfKit
    case vision
}

enum BlockKind: String, Sendable, Codable {
    case heading
    case paragraph
    case caption
    case table
    case figure
    case equation
    case footnote
    case other
}

enum ScriptRunKind: String, Sendable, Codable {
    case superscript
    case `subscript`
}

struct ScriptRun: Sendable, Equatable, Codable {
    var range: Range<Int>
    var kind: ScriptRunKind
}

struct TextBlock: Sendable, Equatable, Codable {
    var text: String
    var kind: BlockKind
    var bounds: CGRect
    var order: Int
    var scripts: [ScriptRun]

    init(text: String, kind: BlockKind, bounds: CGRect, order: Int, scripts: [ScriptRun] = []) {
        self.text = text
        self.kind = kind
        self.bounds = bounds
        self.order = order
        self.scripts = scripts
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        text = try values.decode(String.self, forKey: .text)
        kind = try values.decode(BlockKind.self, forKey: .kind)
        bounds = try values.decode(CGRect.self, forKey: .bounds)
        order = try values.decode(Int.self, forKey: .order)
        scripts = try values.decodeIfPresent([ScriptRun].self, forKey: .scripts) ?? []
    }
}

struct PageText: Sendable, Equatable, Codable {
    var pageIndex: Int
    var blocks: [TextBlock]
    var source: TextSource
}
