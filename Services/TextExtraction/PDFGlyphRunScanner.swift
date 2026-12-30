// Adapter that turns a PDF page content stream into glyph runs with baseline, size and font.
import CoreGraphics
import Foundation

struct GlyphRun: Sendable, Equatable {
    var text: String
    var codes: [Int]
    var start: CGPoint
    var endX: CGFloat
    var size: CGFloat
    var font: Int
}

struct PageGlyphs: Sendable, Equatable {
    var runs: [GlyphRun] = []
    var fonts: [PDFFontProgram] = []
    var bars: [CGRect] = []
}

final class PDFFontCache {
    var programs: [Int: PDFFontProgram] = [:]
}

final class PDFGlyphRunScanner {
    private struct TextState {
        var fontSize: CGFloat = 0
        var charSpacing: CGFloat = 0
        var wordSpacing: CGFloat = 0
        var scale: CGFloat = 1
        var leading: CGFloat = 0
        var rise: CGFloat = 0
        var font: Int?
    }

    private var ctm: CGAffineTransform
    private var saved: [(CGAffineTransform, TextState)] = []
    private var textMatrix = CGAffineTransform.identity
    private var lineMatrix = CGAffineTransform.identity
    private var state = TextState()
    private var fontIndex: [Int: Int] = [:]
    private var glyphs = PageGlyphs()
    private var stream: CGPDFContentStreamRef?
    private var current: GlyphRun?
    private let cache: PDFFontCache

    private init(origin: CGPoint, cache: PDFFontCache) {
        ctm = CGAffineTransform(translationX: -origin.x, y: -origin.y)
        self.cache = cache
    }

    static func glyphs(on page: CGPDFPage, origin: CGPoint, cache: PDFFontCache) -> PageGlyphs {
        guard let table = CGPDFOperatorTableCreate() else { return PageGlyphs() }
        register(table)
        let reader = PDFGlyphRunScanner(origin: origin, cache: cache)
        let stream = CGPDFContentStreamCreateWithPage(page)
        reader.stream = stream
        let scanner = CGPDFScannerCreate(stream, table, Unmanaged.passUnretained(reader).toOpaque())
        CGPDFScannerScan(scanner)
        CGPDFScannerRelease(scanner)
        CGPDFContentStreamRelease(stream)
        CGPDFOperatorTableRelease(table)
        return reader.glyphs
    }

    private static func reader(_ info: UnsafeMutableRawPointer?) -> PDFGlyphRunScanner? {
        info.map { Unmanaged<PDFGlyphRunScanner>.fromOpaque($0).takeUnretainedValue() }
    }

    private static func numbers(_ scanner: CGPDFScannerRef, _ count: Int) -> [CGFloat]? {
        var values: [CGFloat] = []
        for _ in 0..<count {
            var value: CGPDFReal = 0
            guard CGPDFScannerPopNumber(scanner, &value) else { return nil }
            values.append(value)
        }
        return values.reversed()
    }

    private static func register(_ table: CGPDFOperatorTableRef) {
        CGPDFOperatorTableSetCallback(table, "q") { _, info in
            guard let reader = PDFGlyphRunScanner.reader(info) else { return }
            reader.saved.append((reader.ctm, reader.state))
        }
        CGPDFOperatorTableSetCallback(table, "Q") { _, info in
            guard let reader = PDFGlyphRunScanner.reader(info), let last = reader.saved.popLast() else { return }
            reader.ctm = last.0
            reader.state = last.1
        }
        CGPDFOperatorTableSetCallback(table, "cm") { scanner, info in
            guard let reader = PDFGlyphRunScanner.reader(info), let v = PDFGlyphRunScanner.numbers(scanner, 6) else { return }
            reader.ctm = CGAffineTransform(a: v[0], b: v[1], c: v[2], d: v[3], tx: v[4], ty: v[5]).concatenating(reader.ctm)
        }
        CGPDFOperatorTableSetCallback(table, "re") { scanner, info in
            guard let reader = PDFGlyphRunScanner.reader(info), let v = PDFGlyphRunScanner.numbers(scanner, 4) else { return }
            let rect = CGRect(x: v[0], y: v[1], width: v[2], height: v[3]).applying(reader.ctm)
            if rect.height <= 1.5, rect.width >= 3, rect.width <= 200 { reader.glyphs.bars.append(rect) }
        }
        CGPDFOperatorTableSetCallback(table, "BT") { _, info in
            guard let reader = PDFGlyphRunScanner.reader(info) else { return }
            reader.textMatrix = .identity
            reader.lineMatrix = .identity
        }
        CGPDFOperatorTableSetCallback(table, "Tf") { scanner, info in
            guard let reader = PDFGlyphRunScanner.reader(info) else { return }
            var size: CGPDFReal = 0
            var name: UnsafePointer<CChar>?
            guard CGPDFScannerPopNumber(scanner, &size), CGPDFScannerPopName(scanner, &name), let name else { return }
            reader.state.fontSize = size
            reader.state.font = reader.font(named: name)
        }
        CGPDFOperatorTableSetCallback(table, "Td") { scanner, info in
            guard let reader = PDFGlyphRunScanner.reader(info), let v = PDFGlyphRunScanner.numbers(scanner, 2) else { return }
            reader.move(v[0], v[1])
        }
        CGPDFOperatorTableSetCallback(table, "TD") { scanner, info in
            guard let reader = PDFGlyphRunScanner.reader(info), let v = PDFGlyphRunScanner.numbers(scanner, 2) else { return }
            reader.state.leading = -v[1]
            reader.move(v[0], v[1])
        }
        CGPDFOperatorTableSetCallback(table, "Tm") { scanner, info in
            guard let reader = PDFGlyphRunScanner.reader(info), let v = PDFGlyphRunScanner.numbers(scanner, 6) else { return }
            reader.lineMatrix = CGAffineTransform(a: v[0], b: v[1], c: v[2], d: v[3], tx: v[4], ty: v[5])
            reader.textMatrix = reader.lineMatrix
        }
        CGPDFOperatorTableSetCallback(table, "T*") { _, info in
            guard let reader = PDFGlyphRunScanner.reader(info) else { return }
            reader.move(0, -reader.state.leading)
        }
        CGPDFOperatorTableSetCallback(table, "TL") { scanner, info in
            guard let reader = PDFGlyphRunScanner.reader(info), let v = PDFGlyphRunScanner.numbers(scanner, 1) else { return }
            reader.state.leading = v[0]
        }
        CGPDFOperatorTableSetCallback(table, "Tc") { scanner, info in
            guard let reader = PDFGlyphRunScanner.reader(info), let v = PDFGlyphRunScanner.numbers(scanner, 1) else { return }
            reader.state.charSpacing = v[0]
        }
        CGPDFOperatorTableSetCallback(table, "Tw") { scanner, info in
            guard let reader = PDFGlyphRunScanner.reader(info), let v = PDFGlyphRunScanner.numbers(scanner, 1) else { return }
            reader.state.wordSpacing = v[0]
        }
        CGPDFOperatorTableSetCallback(table, "Tz") { scanner, info in
            guard let reader = PDFGlyphRunScanner.reader(info), let v = PDFGlyphRunScanner.numbers(scanner, 1) else { return }
            reader.state.scale = v[0] / 100
        }
        CGPDFOperatorTableSetCallback(table, "Ts") { scanner, info in
            guard let reader = PDFGlyphRunScanner.reader(info), let v = PDFGlyphRunScanner.numbers(scanner, 1) else { return }
            reader.state.rise = v[0]
        }
        CGPDFOperatorTableSetCallback(table, "Tj") { scanner, info in
            guard let reader = PDFGlyphRunScanner.reader(info) else { return }
            var string: CGPDFStringRef?
            guard CGPDFScannerPopString(scanner, &string), let string else { return }
            reader.begin()
            reader.show(string)
            reader.finish()
        }
        CGPDFOperatorTableSetCallback(table, "'") { scanner, info in
            guard let reader = PDFGlyphRunScanner.reader(info) else { return }
            var string: CGPDFStringRef?
            guard CGPDFScannerPopString(scanner, &string), let string else { return }
            reader.move(0, -reader.state.leading)
            reader.begin()
            reader.show(string)
            reader.finish()
        }
        CGPDFOperatorTableSetCallback(table, "\"") { scanner, info in
            guard let reader = PDFGlyphRunScanner.reader(info) else { return }
            var string: CGPDFStringRef?
            guard CGPDFScannerPopString(scanner, &string), let string, let v = PDFGlyphRunScanner.numbers(scanner, 2) else { return }
            reader.state.wordSpacing = v[0]
            reader.state.charSpacing = v[1]
            reader.move(0, -reader.state.leading)
            reader.begin()
            reader.show(string)
            reader.finish()
        }
        CGPDFOperatorTableSetCallback(table, "TJ") { scanner, info in
            guard let reader = PDFGlyphRunScanner.reader(info) else { return }
            var array: CGPDFArrayRef?
            guard CGPDFScannerPopArray(scanner, &array), let array else { return }
            reader.begin()
            for index in 0..<CGPDFArrayGetCount(array) {
                var object: CGPDFObjectRef?
                guard CGPDFArrayGetObject(array, index, &object), let object else { continue }
                if CGPDFObjectGetType(object) == .string {
                    var string: CGPDFStringRef?
                    if CGPDFObjectGetValue(object, .string, &string), let string { reader.show(string) }
                } else {
                    var value: CGPDFReal = 0
                    if CGPDFObjectGetValue(object, .real, &value) { reader.kern(value) }
                }
            }
            reader.finish()
        }
    }

    private func font(named name: UnsafePointer<CChar>) -> Int? {
        guard let stream, let object = CGPDFContentStreamGetResource(stream, "Font", name) else { return nil }
        var dictionary: CGPDFDictionaryRef?
        guard CGPDFObjectGetValue(object, .dictionary, &dictionary), let dictionary else { return nil }
        let key = unsafeBitCast(dictionary, to: Int.self)
        if let known = fontIndex[key] { return known }
        let program: PDFFontProgram
        if let cached = cache.programs[key] {
            program = cached
        } else {
            program = PDFFontProgram(dictionary: dictionary)
            cache.programs[key] = program
        }
        glyphs.fonts.append(program)
        fontIndex[key] = glyphs.fonts.count - 1
        return glyphs.fonts.count - 1
    }

    private func move(_ x: CGFloat, _ y: CGFloat) {
        lineMatrix = CGAffineTransform(translationX: x, y: y).concatenating(lineMatrix)
        textMatrix = lineMatrix
    }

    private func begin() {
        guard let font = state.font else { return }
        let matrix = textMatrix.concatenating(ctm)
        let start = CGPoint(x: 0, y: state.rise).applying(matrix)
        let size = state.fontSize * hypot(matrix.c, matrix.d) * glyphs.fonts[font].unitScale
        current = GlyphRun(text: "", codes: [], start: start, endX: start.x, size: abs(size), font: font)
    }

    private func kern(_ amount: CGFloat) {
        let shift = -amount / 1000 * state.fontSize * state.scale
        textMatrix = CGAffineTransform(translationX: shift, y: 0).concatenating(textMatrix)
        if amount < -180, current?.text.isEmpty == false { current?.text.append(" ") }
    }

    private func show(_ string: CGPDFStringRef) {
        guard let font = state.font, let bytes = CGPDFStringGetBytePtr(string) else { return }
        let program = glyphs.fonts[font]
        let length = CGPDFStringGetLength(string)
        var index = 0
        var advance: CGFloat = 0
        while index < length {
            var code = Int(bytes[index])
            if program.bytesPerCode == 2, index + 1 < length {
                code = code << 8 | Int(bytes[index + 1])
                index += 1
            }
            index += 1
            current?.codes.append(code)
            current?.text.append(program.text(of: code))
            let space = program.bytesPerCode == 1 && code == 32 ? state.wordSpacing : 0
            advance += (program.width(of: code) * state.fontSize + state.charSpacing + space) * state.scale
        }
        textMatrix = CGAffineTransform(translationX: advance, y: 0).concatenating(textMatrix)
    }

    private func finish() {
        guard var run = current else { return }
        current = nil
        run.endX = CGPoint(x: 0, y: state.rise).applying(textMatrix.concatenating(ctm)).x
        if !run.codes.isEmpty { glyphs.runs.append(run) }
    }
}
