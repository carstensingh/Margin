// Checks the reading position caretaker, bookmark conversion and the bookmark section lookup.
import CoreGraphics
import Foundation
import Testing
@testable import Margin

private struct HeadedPagesExtractor: TextExtracting {
    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        guard page != 2 else { throw ExtractionError.recognitionFailed(page) }
        let entries: [(BlockKind, String)] = switch page {
        case 0: [(.heading, "1. Introduction"), (.paragraph, "Opening words of the paper.")]
        case 1: [(.paragraph, "Text that continues."), (.heading, "2. Methods"), (.paragraph, "We sampled four sites.")]
        case 7: [(.heading, "4 | DISCUSSION"), (.paragraph, "Dispersal was wider than expected.")]
        case 3: [(.heading, "OPEN ACCESS"), (.paragraph, "Sampling went on for a year."), (.heading, "3. Results"), (.paragraph, "Urchin density rose.")]
        default: [(.paragraph, "Plain page \(page).")]
        }
        let blocks = entries.enumerated().map { index, entry in
            TextBlock(text: entry.1, kind: entry.0, bounds: CGRect(x: 40, y: 700 - 80 * CGFloat(index), width: 300, height: 60), order: index)
        }
        return PageText(pageIndex: page, blocks: blocks, source: .pdfKit)
    }
}

struct ReadingPositionTests {
    private func position(_ page: Int) -> ReadingPosition {
        ReadingPosition(pageIndex: page, anchor: nil, mode: .reflowed)
    }

    private func bookmark(page: Int, text: String) -> BookmarkSnapshot {
        BookmarkSnapshot(id: BookmarkID(), paperID: PaperID(), pageIndex: page, anchorText: text, anchorBefore: "", readingMode: .reflowed, datePlaced: .now)
    }

    @Test func caretakerRestoresNewestFirstAndSkipsRepeats() {
        var caretaker = ReadingPositionCaretaker()
        caretaker.save(position(1))
        caretaker.save(position(1))
        caretaker.save(position(4))
        #expect(caretaker.saved.count == 2)
        #expect(caretaker.restore() == position(4))
        #expect(caretaker.restore() == position(1))
        #expect(caretaker.restore() == nil)
        #expect(caretaker.isEmpty)
    }

    @Test func caretakerDropsTheOldestBeyondItsLimit() {
        var caretaker = ReadingPositionCaretaker(limit: 3)
        for page in 0..<5 { caretaker.save(position(page)) }
        #expect(caretaker.saved.map(\.pageIndex) == [2, 3, 4])
    }

    @Test func bookmarkConversionKeepsPageAnchorAndTakesTheCurrentMode() {
        let anchor = TextAnchor(quoted: "urchin density rose", before: "after the heatwave", after: "sharply", pageIndex: 5)
        let draft = BookmarkPlacement.draft(for: ReadingPosition(pageIndex: 5, anchor: anchor, mode: .column))
        #expect(draft == BookmarkDraft(pageIndex: 5, anchorText: "urchin density rose", anchorBefore: "after the heatwave", readingMode: .column))
        let stored = BookmarkSnapshot(id: BookmarkID(), paperID: PaperID(), pageIndex: 5, anchorText: draft.anchorText, anchorBefore: draft.anchorBefore, readingMode: .column, datePlaced: .now)
        let restored = BookmarkPlacement.position(of: stored, mode: .reflowed)
        #expect(restored.pageIndex == 5)
        #expect(restored.mode == .reflowed)
        #expect(restored.anchor?.quoted == "urchin density rose")
        #expect(restored.anchor?.before == "after the heatwave")
        #expect(BookmarkPlacement.position(of: bookmark(page: 2, text: ""), mode: .column).anchor == nil)
    }

    @Test func sectionIsTheNearestHeadingAtOrBeforeTheBookmark() async {
        let finder = BookmarkSectionFinder(extractor: HeadedPagesExtractor())
        let document = DocumentHandle(paperID: PaperID(), fileURL: URL(filePath: "/dev/null"))
        #expect(await finder.section(for: bookmark(page: 1, text: "We sampled four sites."), in: document) == "2. Methods")
        #expect(await finder.section(for: bookmark(page: 1, text: "Text that continues."), in: document) == "1. Introduction")
        #expect(await finder.section(for: bookmark(page: 3, text: "Sampling went on for a year."), in: document) == "2. Methods")
        #expect(await finder.section(for: bookmark(page: 3, text: "Urchin density rose."), in: document) == "3. Results")
        #expect(await finder.section(for: bookmark(page: 0, text: ""), in: document) == nil)
        #expect(await finder.section(for: bookmark(page: 7, text: "Dispersal was wider than expected."), in: document) == "4 DISCUSSION")
        #expect(await BookmarkSectionFinder(extractor: HeadedPagesExtractor(), reach: 1).section(for: bookmark(page: 5, text: ""), in: document) == nil)
    }
}
