// Typed identifier wrapper so IDs of different entities cannot be mixed up.
import Foundation

struct Identifier<Entity>: Hashable, Sendable, Codable {
    let rawValue: UUID

    init(_ rawValue: UUID = UUID()) {
        self.rawValue = rawValue
    }
}

typealias PaperID = Identifier<Paper>
typealias ShelfID = Identifier<Shelf>
typealias HighlightID = Identifier<Highlight>
typealias BookmarkID = Identifier<Bookmark>
