// Write-side values that repositories accept: drafts for inserts, changes for updates, sort orders.
import Foundation

struct PaperDraft: Sendable, Equatable {
    var title: String
    var authors: [String]
    var year: Int?
    var journal: String?
    var doi: String?
    var metadataSource: MetadataSource
    var fileName: String
    var fileType: FileType
    var license: String?
    var shelfIDs: [ShelfID]
}

struct PaperDetailsChange: Sendable, Equatable {
    var title: String
    var authors: [String]
    var journal: String?
    var year: Int?
    var doi: String?
}

enum PaperChange: Sendable, Equatable {
    case metadata(PaperMetadata)
    case details(PaperDetailsChange)
    case lastOpened(Date)
    case preferredReadingMode(ReadingMode)
    case shelves([ShelfID])
}

enum PaperSort: Sendable, Equatable {
    case dateAdded
    case lastOpened
    case title
}

struct HighlightDraft: Sendable, Equatable {
    var paperID: PaperID
    var anchor: TextAnchor
    var section: String?
    var color: HighlightColor
    var note: String?
}

enum HighlightChange: Sendable, Equatable {
    case note(String?)
    case section(String?)
    case color(HighlightColor)
}

struct BookmarkDraft: Sendable, Equatable {
    var pageIndex: Int
    var anchorText: String
    var anchorBefore: String
    var readingMode: ReadingMode
}

enum RepositoryChange: Sendable, Equatable {
    case inserted(UUID)
    case updated(UUID)
    case deleted(UUID)
}
