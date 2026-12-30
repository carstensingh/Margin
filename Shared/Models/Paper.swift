// SwiftData model for an imported paper and its file, details, shelves, highlights and bookmark.
import Foundation
import SwiftData

@Model
final class Paper {
    @Attribute(.unique) var id: UUID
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
    @Relationship(inverse: \Shelf.papers) var shelves: [Shelf]
    @Relationship(deleteRule: .cascade, inverse: \Highlight.paper) var highlights: [Highlight]
    @Relationship(deleteRule: .cascade, inverse: \Bookmark.paper) var bookmark: Bookmark?

    init(
        id: UUID = UUID(),
        title: String,
        authors: [String] = [],
        year: Int? = nil,
        journal: String? = nil,
        doi: String? = nil,
        metadataSource: MetadataSource,
        fileName: String,
        fileType: FileType = .pdf,
        license: String? = nil,
        dateAdded: Date = .now,
        lastOpened: Date? = nil,
        preferredReadingMode: ReadingMode = .reflowed
    ) {
        self.id = id
        self.title = title
        self.authors = authors
        self.year = year
        self.journal = journal
        self.doi = doi
        self.metadataSource = metadataSource
        self.fileName = fileName
        self.fileType = fileType
        self.license = license
        self.dateAdded = dateAdded
        self.lastOpened = lastOpened
        self.preferredReadingMode = preferredReadingMode
        self.shelves = []
        self.highlights = []
        self.bookmark = nil
    }

    var snapshot: PaperSnapshot {
        PaperSnapshot(
            id: PaperID(id),
            title: title,
            authors: authors,
            year: year,
            journal: journal,
            doi: doi,
            metadataSource: metadataSource,
            fileName: fileName,
            fileType: fileType,
            license: license,
            dateAdded: dateAdded,
            lastOpened: lastOpened,
            preferredReadingMode: preferredReadingMode,
            shelfIDs: shelves.map { ShelfID($0.id) },
            highlightCount: highlights.count,
            hasBookmark: bookmark != nil
        )
    }
}
