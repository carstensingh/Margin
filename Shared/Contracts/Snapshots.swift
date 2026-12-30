// Sendable value copies of the SwiftData models, returned by repositories to view models.
import Foundation

struct PaperSnapshot: Sendable, Equatable, Identifiable {
    var id: PaperID
    var title: String
    var authors: [String]
    var year: Int?
    var journal: String?
    var doi: String?
    var metadataSource: MetadataSource
    var fileName: String
    var fileType: FileType
    var license: String?
    var dateAdded: Date
    var lastOpened: Date?
    var preferredReadingMode: ReadingMode
    var shelfIDs: [ShelfID]
    var highlightCount: Int
    var hasBookmark: Bool
}

struct ShelfSnapshot: Sendable, Equatable, Identifiable {
    var id: ShelfID
    var name: String
    var sortOrder: Int
    var paperCount: Int
}

struct HighlightSnapshot: Sendable, Equatable, Identifiable {
    var id: HighlightID
    var paperID: PaperID
    var anchor: TextAnchor
    var section: String?
    var color: HighlightColor
    var note: String?
    var dateCreated: Date
    var dateModified: Date
}

struct BookmarkSnapshot: Sendable, Equatable, Identifiable {
    var id: BookmarkID
    var paperID: PaperID
    var pageIndex: Int
    var anchorText: String
    var anchorBefore: String
    var readingMode: ReadingMode
    var datePlaced: Date
}
