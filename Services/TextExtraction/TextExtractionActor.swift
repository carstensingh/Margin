// Owns the open PDF document and reads page text with PDFKit or Vision off the main actor.
import CoreGraphics
import Foundation
import OSLog
import PDFKit
import UIKit
import Vision

actor TextExtractionActor {
    private var openURL: URL?
    private var openDocument: PDFDocument?
    private var fontCache = PDFFontCache()

    private func page(_ index: Int, of handle: DocumentHandle) throws -> PDFPage {
        if openURL != handle.fileURL || openDocument == nil {
            guard let loaded = PDFDocument(url: handle.fileURL) else { throw ExtractionError.documentUnavailable }
            openURL = handle.fileURL
            openDocument = loaded
            fontCache = PDFFontCache()
        }
        guard let document = openDocument, index >= 0, index < document.pageCount, let page = document.page(at: index) else {
            throw ExtractionError.pageOutOfRange(index)
        }
        return page
    }

    func hasTextLayer(page index: Int, of handle: DocumentHandle) throws -> Bool {
        let text = try page(index, of: handle).string ?? ""
        return text.unicodeScalars.lazy.filter { !CharacterSet.whitespacesAndNewlines.contains($0) }.count >= 20
    }

    private struct PageFragments {
        var url: URL
        var index: Int
        var size: CGSize
        var first: [TextFragment]
        var dominant: [TextFragment]
        var symbols: [Unicode.Scalar: String]
    }

    private var lastFragments: PageFragments?

    private func dominantFontSize(_ attributed: NSAttributedString) -> CGFloat {
        var weight: [CGFloat: Int] = [:]
        attributed.enumerateAttribute(.font, in: NSRange(location: 0, length: attributed.length)) { value, range, _ in
            guard let font = value as? UIFont else { return }
            weight[font.pointSize, default: 0] += range.length
        }
        return weight.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key ?? 0
    }

    private func fragments(page index: Int, of handle: DocumentHandle) throws -> PageFragments {
        if let lastFragments, lastFragments.url == handle.fileURL, lastFragments.index == index { return lastFragments }
        let page = try page(index, of: handle)
        let box = page.bounds(for: .cropBox)
        var first: [TextFragment] = []
        var strings: [NSAttributedString?] = []
        var capitalLines: Set<Int> = []
        let geometry = LineGeometry()
        for line in page.selection(for: box)?.selectionsByLine() ?? [] {
            let bounds = line.bounds(for: page).offsetBy(dx: -box.minX, dy: -box.minY)
            let attributed = line.attributedString
            var size: CGFloat = 0
            if let attributed, attributed.length > 0 {
                size = (attributed.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)?.pointSize ?? 0
            }
            let text = line.string ?? ""
            let fontSize = size > 0 ? size : 0.8 * bounds.height
            let capitals = text.count <= 80 && text.contains(" ") && text.filter(\.isLetter).count >= 4 && !text.contains(where: \.isLowercase) && CaptionLabel.kind(of: text) == nil
            if capitals { capitalLines.insert(first.count) }
            first.append(TextFragment(text: text, bounds: bounds, fontSize: fontSize))
            strings.append(attributed)
        }
        var symbols: [Unicode.Scalar: String] = [:]
        if page.rotation == 0, let reference = page.pageRef {
            let glyphs = PDFGlyphRunScanner.glyphs(on: reference, origin: box.origin, cache: fontCache)
            for index in capitalLines.sorted() {
                let runs = glyphs.runs.filter { run in
                    let middle = (run.start.x + max(run.start.x, run.endX)) / 2
                    return first[index].bounds.insetBy(dx: -1, dy: -1).contains(CGPoint(x: middle, y: run.start.y))
                }
                if let closed = geometry.closedCapitals(first[index].text, runs: runs, size: first[index].fontSize) {
                    first[index].text = closed
                }
            }
            first = ScriptText.marked(first, glyphs: glyphs)
            symbols = SymbolFontText.pageMap(glyphs)
        }
        var dominant: [TextFragment] = []
        if MathColumnLayout().applies(to: first, pageSize: box.size) {
            dominant = zip(first, strings).map { fragment, attributed in
                let common = attributed.map(dominantFontSize) ?? 0
                return TextFragment(text: fragment.text, bounds: fragment.bounds, fontSize: common > 0 ? common : fragment.fontSize, display: fragment.display)
            }
        }
        let result = PageFragments(url: handle.fileURL, index: index, size: box.size, first: first, dominant: dominant, symbols: symbols)
        lastFragments = result
        return result
    }

    func pdfKitText(page index: Int, of handle: DocumentHandle) throws -> PageText {
        let found = try fragments(page: index, of: handle)
        let blocks = PageLayoutAnalyzer(sizesAreExact: true).blocks(from: found.first, presets: [], pageSize: found.size)
        return PageText(pageIndex: index, blocks: try withFigures(ScriptText.resolved(SymbolFontText.repaired(blocks, symbols: found.symbols)), page: index, of: handle), source: .pdfKit)
    }

    func mathColumnText(page index: Int, of handle: DocumentHandle) throws -> PageText? {
        let found = try fragments(page: index, of: handle)
        guard !found.dominant.isEmpty, let rebuilt = MathColumnLayout().lines(from: found.dominant, pageSize: found.size) else { return nil }
        let blocks = PageLayoutAnalyzer(sizesAreExact: true)
            .blocks(fromLines: rebuilt.lines, corridors: rebuilt.corridors, presets: [], pageSize: found.size)
        return PageText(pageIndex: index, blocks: try withFigures(ScriptText.resolved(SymbolFontText.repaired(blocks, symbols: found.symbols)), page: index, of: handle), source: .pdfKit)
    }

    func visionText(page index: Int, of handle: DocumentHandle) async throws -> PageText {
        let page = try page(index, of: handle)
        let box = page.bounds(for: .cropBox)
        guard let image = render(page, box: box, longSide: 2600) else { throw ExtractionError.recognitionFailed(index) }
        let observations: [DocumentObservation]
        do {
            observations = try await RecognizeDocumentsRequest().perform(on: image)
        } catch {
            Logger(subsystem: "com.carstensingh.margin", category: "extraction").error("Vision failed on page \(index): \(error)")
            throw ExtractionError.recognitionFailed(index)
        }
        guard let document = observations.first?.document else {
            return PageText(pageIndex: index, blocks: [], source: .vision)
        }
        func pageRect(_ normalized: NormalizedRect) -> CGRect {
            let rect = normalized.cgRect
            return CGRect(x: rect.minX * box.width, y: rect.minY * box.height, width: rect.width * box.width, height: rect.height * box.height)
        }
        let tables = document.tables.map { table in
            let text = table.rows
                .map { row in row.map { $0.content.text.transcript.replacing("\n", with: " ") }.joined(separator: "\t") }
                .joined(separator: "\n")
            return TextBlock(text: text, kind: .table, bounds: pageRect(table.boundingRegion.boundingBox), order: 0)
        }
        let fragments = document.text.lines.map { line in
            let bounds = pageRect(line.boundingBox)
            return TextFragment(text: line.transcript, bounds: bounds, fontSize: 0.75 * bounds.height)
        }
        let blocks = PageLayoutAnalyzer(sizesAreExact: false).blocks(from: fragments, presets: tables.filter { !$0.text.isEmpty }, pageSize: box.size)
        return PageText(pageIndex: index, blocks: try withFigures(blocks, page: index, of: handle), source: .vision)
    }

    private func withFigures(_ blocks: [TextBlock], page index: Int, of handle: DocumentHandle) throws -> [TextBlock] {
        let detector = FigureRegionDetector()
        let blocks = CaptionLabel.joiningBodies(blocks)
        let page = try page(index, of: handle)
        let box = page.bounds(for: .cropBox)
        guard let ink = inkMap(page, box: box) else { return blocks }
        guard !detector.figureCaptions(in: blocks).isEmpty else {
            return detector.blocks(addingLoneFigureTo: blocks, ink: ink, pageSize: box.size)
        }
        return detector.blocks(addingFiguresTo: blocks, ink: ink, pageSize: box.size)
    }

    private func inkMap(_ page: PDFPage, box: CGRect) -> InkMap? {
        let width = Int(box.width.rounded())
        let height = Int(box.height.rounded())
        guard width > 0, height > 0 else { return nil }
        var gray = [UInt8](repeating: 255, count: width * height)
        let drawn = gray.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.translateBy(x: -box.minX, y: -box.minY)
            page.draw(with: .cropBox, to: context)
            return true
        }
        return drawn ? InkMap(gray: gray, width: width, height: height, scale: 1) : nil
    }

    private func render(_ page: PDFPage, box: CGRect, longSide: CGFloat) -> CGImage? {
        let scale = longSide / max(box.width, box.height, 1)
        let width = Int((box.width * scale).rounded())
        let height = Int((box.height * scale).rounded())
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
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        page.draw(with: .cropBox, to: context)
        return context.makeImage()
    }
}
