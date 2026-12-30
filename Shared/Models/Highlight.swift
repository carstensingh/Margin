// SwiftData model for a highlight anchored by quoted text and its surrounding words.
import Foundation
import SwiftData

@Model
final class Highlight {
    @Attribute(.unique) var id: UUID
    var paper: Paper?
    var quotedText: String
    var textBefore: String
    var textAfter: String
    var pageIndex: Int
    var section: String?
    var color: HighlightColor
    var note: String?
    var dateCreated: Date
    var dateModified: Date

    init(
        id: UUID = UUID(),
        paper: Paper?,
        quotedText: String,
        textBefore: String,
        textAfter: String,
        pageIndex: Int,
        section: String? = nil,
        color: HighlightColor,
        note: String? = nil,
        dateCreated: Date = .now,
        dateModified: Date = .now
    ) {
        self.id = id
        self.paper = paper
        self.quotedText = quotedText
        self.textBefore = textBefore
        self.textAfter = textAfter
        self.pageIndex = pageIndex
        self.section = section
        self.color = color
        self.note = note
        self.dateCreated = dateCreated
        self.dateModified = dateModified
    }

    var anchor: TextAnchor {
        TextAnchor(quoted: quotedText, before: textBefore, after: textAfter, pageIndex: pageIndex)
    }

    var snapshot: HighlightSnapshot? {
        guard let paper else { return nil }
        return HighlightSnapshot(
            id: HighlightID(id),
            paperID: PaperID(paper.id),
            anchor: anchor,
            section: section,
            color: color,
            note: note,
            dateCreated: dateCreated,
            dateModified: dateModified
        )
    }
}
