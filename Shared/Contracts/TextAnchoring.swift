// Anchor resolution seam: normalized exact match, then quote only, then page only.
import Foundation

enum AnchorResolution: Sendable, Equatable {
    case exact(Range<Int>)
    case quoteOnly(Range<Int>)
    case pageOnly
}

protocol TextAnchoring: Sendable {
    func normalize(_ text: String) -> String
    func resolve(_ anchor: TextAnchor, in page: PageText) -> AnchorResolution
    func section(for anchor: TextAnchor, pages: [PageText]) -> String?
}
