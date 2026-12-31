// First outline handler: entries from the PDF's built-in outline, nested one level.
import Foundation
import PDFKit

struct PDFOutlineHandler: OutlineHandler {
    let next: (any OutlineHandler)?
    private let anchors: OutlineAnchors

    init(extractor: (any TextExtracting)?, next: (any OutlineHandler)?) {
        anchors = OutlineAnchors(extractor: extractor)
        self.next = next
    }

    func outline(for document: DocumentHandle) async -> [OutlineEntry] {
        let items = items(at: document.fileURL)
        guard !items.isEmpty else {
            return await next?.outline(for: document) ?? []
        }
        return await anchors.entries(from: items, in: document)
    }

    private func items(at url: URL) -> [OutlineItem] {
        guard let document = PDFDocument(url: url), var root = document.outlineRoot else { return [] }
        if root.numberOfChildren == 1, let only = root.child(at: 0), only.numberOfChildren > 0 {
            root = only
        }
        var items: [OutlineItem] = []
        collect(from: root, level: 0, in: document, into: &items)
        return items
    }

    private func point(of destination: PDFDestination?, on page: PDFPage) -> CGPoint? {
        guard let point = destination?.point, point.y != kPDFDestinationUnspecifiedValue, point.y > 0 else { return nil }
        let box = page.bounds(for: .cropBox)
        let x = point.x == kPDFDestinationUnspecifiedValue ? 0 : point.x - box.minX
        return CGPoint(x: x, y: point.y - box.minY)
    }

    private func collect(from node: PDFOutline, level: Int, in document: PDFDocument, into items: inout [OutlineItem]) {
        for index in 0..<node.numberOfChildren {
            guard let child = node.child(at: index) else { continue }
            let title = (child.label ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
            let destination = child.destination ?? (child.action as? PDFActionGoTo)?.destination
            if !title.isEmpty, let page = destination?.page {
                items.append(OutlineItem(title: title, level: min(level, 1), pageIndex: document.index(for: page), point: point(of: destination, on: page)))
            }
            collect(from: child, level: level + 1, in: document, into: &items)
        }
    }
}
