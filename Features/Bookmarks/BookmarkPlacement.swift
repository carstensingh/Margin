// Converts between reading positions and the stored bookmark values in both directions.
import Foundation

enum BookmarkPlacement {
    static func draft(for position: ReadingPosition) -> BookmarkDraft {
        BookmarkDraft(
            pageIndex: position.pageIndex,
            anchorText: position.anchor?.quoted ?? "",
            anchorBefore: position.anchor?.before ?? "",
            readingMode: position.mode
        )
    }

    static func position(of bookmark: BookmarkSnapshot, mode: ReadingMode) -> ReadingPosition {
        let anchor = bookmark.anchorText.isEmpty
            ? nil
            : TextAnchor(quoted: bookmark.anchorText, before: bookmark.anchorBefore, after: "", pageIndex: bookmark.pageIndex)
        return ReadingPosition(pageIndex: bookmark.pageIndex, anchor: anchor, mode: mode)
    }
}
