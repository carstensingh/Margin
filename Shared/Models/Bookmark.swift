// SwiftData model for the single hand-placed bookmark of a paper.
import Foundation
import SwiftData

@Model
final class Bookmark {
    @Attribute(.unique) var id: UUID
    var paper: Paper?
    var pageIndex: Int
    var anchorText: String
    var anchorBefore: String
    var readingMode: ReadingMode
    var datePlaced: Date

    init(
        id: UUID = UUID(),
        paper: Paper?,
        pageIndex: Int,
        anchorText: String,
        anchorBefore: String,
        readingMode: ReadingMode,
        datePlaced: Date = .now
    ) {
        self.id = id
        self.paper = paper
        self.pageIndex = pageIndex
        self.anchorText = anchorText
        self.anchorBefore = anchorBefore
        self.readingMode = readingMode
        self.datePlaced = datePlaced
    }

    var snapshot: BookmarkSnapshot? {
        guard let paper else { return nil }
        return BookmarkSnapshot(
            id: BookmarkID(id),
            paperID: PaperID(paper.id),
            pageIndex: pageIndex,
            anchorText: anchorText,
            anchorBefore: anchorBefore,
            readingMode: readingMode,
            datePlaced: datePlaced
        )
    }
}
