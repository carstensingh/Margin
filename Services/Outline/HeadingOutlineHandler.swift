// Second outline handler: entries from extracted heading blocks, numbered subsections nested one level.
import Foundation
import PDFKit

struct HeadingOutlineHandler: OutlineHandler {
    let next: (any OutlineHandler)?
    private let anchors: OutlineAnchors

    init(extractor: any TextExtracting, next: (any OutlineHandler)?) {
        anchors = OutlineAnchors(extractor: extractor)
        self.next = next
    }

    static func level(of title: String) -> Int {
        title.prefixMatch(of: /\s*(?:\d+|[A-Z])\.\d+/) == nil ? 0 : 1
    }

    static func title(from text: String) -> String {
        let words = text.split(whereSeparator: \.isWhitespace)
        let letters = words.reduce(0) { $0 + $1.count }
        if words.count >= 4, letters <= words.count * 2 {
            return words.joined()
        }
        return words.joined(separator: " ")
    }

    static func startsBody(_ title: String) -> Bool {
        let plain = OutlineAnchors.normalized(title)
        let name = String(plain.drop { $0.isNumber })
        return ["abstract", "summary", "introduction"].contains(name) || title.prefixMatch(of: /\s*\d+[\s.|]/) != nil
    }

    func outline(for document: DocumentHandle) async -> [OutlineEntry] {
        let pageCount = PDFDocument(url: document.fileURL)?.pageCount ?? 0
        var entries: [OutlineEntry] = []
        for pageIndex in 0..<pageCount {
            guard let page = await anchors.page(pageIndex, of: document) else { continue }
            for block in page.blocks.sorted(by: { $0.order < $1.order }) where block.kind == .heading {
                let title = HeadingOutlineHandler.title(from: block.text)
                guard title.count >= 2, title.count <= 120 else { continue }
                entries.append(OutlineEntry(
                    id: entries.count,
                    title: title,
                    level: HeadingOutlineHandler.level(of: title),
                    pageIndex: pageIndex,
                    anchor: OutlineAnchors.anchor(for: block, pageIndex: pageIndex)
                ))
            }
        }
        if let start = entries.firstIndex(where: { $0.pageIndex == 0 && HeadingOutlineHandler.startsBody($0.title) }) {
            entries.removeFirst(start)
            entries = entries.enumerated().map { index, entry in
                var numbered = entry
                numbered.id = index
                return numbered
            }
        }
        guard !entries.isEmpty else {
            return await next?.outline(for: document) ?? []
        }
        return entries
    }
}
