// Renders PDF pages or page regions to images off the main actor for the reading views.
import CoreGraphics
import Foundation
import PDFKit

enum PageBackground: Sendable {
    case paper

    var components: (red: CGFloat, green: CGFloat, blue: CGFloat) {
        (1, 253 / 255, 249 / 255)
    }
}

struct PageSelection: Sendable, Equatable {
    var text: String
    var rects: [CGRect]
}

actor PageImageRenderer {
    private var openURL: URL?
    private var openDocument: PDFDocument?

    private func page(_ index: Int, of url: URL) -> PDFPage? {
        if openURL != url || openDocument == nil {
            openURL = url
            openDocument = PDFDocument(url: url)
        }
        guard let document = openDocument, index >= 0, index < document.pageCount else { return nil }
        return document.page(at: index)
    }

    func pageCount(of url: URL) -> Int? {
        if openURL != url || openDocument == nil {
            openURL = url
            openDocument = PDFDocument(url: url)
        }
        return openDocument.map(\.pageCount)
    }

    func rects(of anchor: TextAnchor, page index: Int, of url: URL) -> [CGRect] {
        guard let page = page(index, of: url), let string = page.string else { return [] }
        guard let range = TextAnchorService().range(of: anchor, in: string) else { return [] }
        return lineRects(page.selection(for: NSRange(range, in: string)), on: page)
    }

    func selection(page index: Int, of url: URL, from start: CGPoint, to end: CGPoint?) -> PageSelection? {
        guard let page = page(index, of: url) else { return nil }
        let origin = page.bounds(for: .cropBox).origin
        let first = CGPoint(x: start.x + origin.x, y: start.y + origin.y)
        let found: PDFSelection?
        if let end {
            found = page.selection(from: first, to: CGPoint(x: end.x + origin.x, y: end.y + origin.y))
        } else {
            found = page.selectionForWord(at: first)
        }
        let rects = lineRects(found, on: page)
        guard let text = found?.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !rects.isEmpty else { return nil }
        return PageSelection(text: text, rects: rects)
    }

    private func lineRects(_ selection: PDFSelection?, on page: PDFPage) -> [CGRect] {
        guard let selection else { return [] }
        let origin = page.bounds(for: .cropBox).origin
        return selection.selectionsByLine()
            .map { $0.bounds(for: page).offsetBy(dx: -origin.x, dy: -origin.y) }
            .filter { $0.width > 1 && $0.height > 1 }
    }

    func pageSize(_ index: Int, of url: URL) -> CGSize? {
        page(index, of: url)?.bounds(for: .cropBox).size
    }

    func image(page index: Int, of url: URL, region: CGRect?, background: PageBackground, pixelsPerPoint: CGFloat, maxPixels: CGFloat) -> CGImage? {
        guard let page = page(index, of: url) else { return nil }
        let whole = CGRect(origin: .zero, size: page.bounds(for: .cropBox).size)
        let area = (region ?? whole).intersection(whole)
        guard !area.isNull, area.width > 1, area.height > 1 else { return nil }
        let scale = min(pixelsPerPoint, maxPixels / max(area.width, area.height))
        let width = Int((area.width * scale).rounded())
        let height = Int((area.height * scale).rounded())
        guard width > 0, height > 0 else { return nil }
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        let fill = background.components
        context.setFillColor(red: fill.red, green: fill.green, blue: fill.blue, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -area.minX, y: -area.minY)
        page.draw(with: .cropBox, to: context)
        return context.makeImage()
    }
}
