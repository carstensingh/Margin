// Finds the nearest section heading at or before a bookmark for the bookmark card.
import Foundation
import OSLog

protocol BookmarkSectionFinding: Sendable {
    func section(for bookmark: BookmarkSnapshot, in document: DocumentHandle) async -> String?
}

struct BookmarkSectionFinder: BookmarkSectionFinding {
    let extractor: any TextExtracting
    var anchors = TextAnchorService()
    var reach = 6
    private let logger = Logger(subsystem: "com.carstensingh.margin", category: "reader")

    func section(for bookmark: BookmarkSnapshot, in document: DocumentHandle) async -> String? {
        let first = max(bookmark.pageIndex - reach, 0)
        for page in stride(from: bookmark.pageIndex, through: first, by: -1) {
            let text: PageText
            do {
                text = try await extractor.extract(page: page, of: document)
            } catch {
                logger.error("Section lookup skipped page \(page): \(error)")
                continue
            }
            let blocks = text.blocks.sorted { $0.order < $1.order }
            var limit = blocks.count
            if page == bookmark.pageIndex {
                let anchor = BookmarkPlacement.position(of: bookmark, mode: bookmark.readingMode).anchor
                let marked = anchor.flatMap { anchor in blocks.firstIndex { anchors.matches(anchor, text: $0.text) } }
                limit = marked.map { $0 + 1 } ?? 0
            }
            if let heading = blocks.prefix(limit).last(where: { TextAnchorService.isSection($0) }) {
                return TextAnchorService.sectionLabel(heading.text)
            }
        }
        return nil
    }
}
