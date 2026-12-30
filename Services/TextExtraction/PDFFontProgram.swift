// Reads a PDF font dictionary: ToUnicode map, glyph widths and bytes per character code.
import CoreGraphics
import Foundation

struct PDFFontProgram: Sendable, Equatable {
    var name = ""
    var bytesPerCode = 1
    var unicode: [Int: String] = [:]
    var hasToUnicode = false
    var widths: [Int: CGFloat] = [:]
    var defaultWidth: CGFloat = 0.5
    var unitScale: CGFloat = 1

    func width(of code: Int) -> CGFloat {
        widths[code] ?? defaultWidth
    }

    func text(of code: Int) -> String {
        if let mapped = unicode[code] { return mapped }
        guard bytesPerCode == 1, code >= 0x20, let scalar = Unicode.Scalar(code) else { return "\u{FFFD}" }
        return String(scalar)
    }

    init() {}

    init(dictionary: CGPDFDictionaryRef) {
        var base: UnsafePointer<CChar>?
        if CGPDFDictionaryGetName(dictionary, "BaseFont", &base), let base { name = String(cString: base) }
        var subtype: UnsafePointer<CChar>?
        CGPDFDictionaryGetName(dictionary, "Subtype", &subtype)
        let kind = subtype.map { String(cString: $0) } ?? ""
        var stream: CGPDFStreamRef?
        if CGPDFDictionaryGetStream(dictionary, "ToUnicode", &stream), let stream {
            var format = CGPDFDataFormat.raw
            if let data = CGPDFStreamCopyData(stream, &format) as Data? {
                unicode = PDFFontProgram.unicodeMap(cmap: [UInt8](data))
                hasToUnicode = !unicode.isEmpty
            }
        }
        if kind == "Type0" {
            bytesPerCode = 2
            defaultWidth = 1
            readDescendant(dictionary)
        } else {
            readSimpleWidths(dictionary, isType3: kind == "Type3")
        }
    }

    private mutating func readSimpleWidths(_ dictionary: CGPDFDictionaryRef, isType3: Bool) {
        var unit: CGFloat = 0.001
        if isType3 {
            var matrix: CGPDFArrayRef?
            var a: CGPDFReal = 0.001
            var d: CGPDFReal = 0.001
            if CGPDFDictionaryGetArray(dictionary, "FontMatrix", &matrix), let matrix {
                CGPDFArrayGetNumber(matrix, 0, &a)
                CGPDFArrayGetNumber(matrix, 3, &d)
            }
            unit = abs(a)
            unitScale = abs(d) * 1000
        }
        var first: CGPDFInteger = 0
        var array: CGPDFArrayRef?
        guard CGPDFDictionaryGetInteger(dictionary, "FirstChar", &first),
              CGPDFDictionaryGetArray(dictionary, "Widths", &array), let array else { return }
        for index in 0..<CGPDFArrayGetCount(array) {
            var value: CGPDFReal = 0
            if CGPDFArrayGetNumber(array, index, &value) { widths[first + index] = value * unit }
        }
    }

    private mutating func readDescendant(_ dictionary: CGPDFDictionaryRef) {
        var descendants: CGPDFArrayRef?
        var descendant: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetArray(dictionary, "DescendantFonts", &descendants), let descendants,
              CGPDFArrayGetDictionary(descendants, 0, &descendant), let descendant else { return }
        var standard: CGPDFReal = 1000
        if CGPDFDictionaryGetNumber(descendant, "DW", &standard) { defaultWidth = standard / 1000 }
        var array: CGPDFArrayRef?
        guard CGPDFDictionaryGetArray(descendant, "W", &array), let array else { return }
        let count = CGPDFArrayGetCount(array)
        var index = 0
        while index + 1 < count {
            var start: CGPDFInteger = 0
            guard CGPDFArrayGetInteger(array, index, &start) else { break }
            var list: CGPDFArrayRef?
            if CGPDFArrayGetArray(array, index + 1, &list), let list {
                for offset in 0..<CGPDFArrayGetCount(list) {
                    var value: CGPDFReal = 0
                    if CGPDFArrayGetNumber(list, offset, &value) { widths[start + offset] = value / 1000 }
                }
                index += 2
            } else {
                var end: CGPDFInteger = 0
                var value: CGPDFReal = 0
                guard index + 2 < count, CGPDFArrayGetInteger(array, index + 1, &end), CGPDFArrayGetNumber(array, index + 2, &value) else { break }
                if end >= start, end - start < 70000 {
                    for code in start...end { widths[code] = value / 1000 }
                }
                index += 3
            }
        }
    }

    private enum Token: Equatable {
        case hex([UInt8])
        case open
        case close
        case word(String)
    }

    private static func tokens(_ bytes: [UInt8]) -> [Token] {
        var result: [Token] = []
        var index = 0
        func hexValue(_ byte: UInt8) -> UInt8? {
            switch byte {
            case 48...57: return byte - 48
            case 65...70: return byte - 55
            case 97...102: return byte - 87
            default: return nil
            }
        }
        while index < bytes.count {
            let byte = bytes[index]
            if byte == 60, index + 1 < bytes.count, bytes[index + 1] != 60 {
                var digits: [UInt8] = []
                index += 1
                while index < bytes.count, bytes[index] != 62 {
                    if let value = hexValue(bytes[index]) { digits.append(value) }
                    index += 1
                }
                if digits.count % 2 == 1 { digits.append(0) }
                var packed: [UInt8] = []
                for pair in stride(from: 0, to: digits.count, by: 2) { packed.append(digits[pair] << 4 | digits[pair + 1]) }
                result.append(.hex(packed))
                index += 1
            } else if byte == 60 {
                index += 2
            } else if byte == 91 {
                result.append(.open)
                index += 1
            } else if byte == 93 {
                result.append(.close)
                index += 1
            } else if (65...90).contains(byte) || (97...122).contains(byte) {
                var end = index
                while end < bytes.count, (65...90).contains(bytes[end]) || (97...122).contains(bytes[end]) { end += 1 }
                result.append(.word(String(decoding: bytes[index..<end], as: UTF8.self)))
                index = end
            } else {
                index += 1
            }
        }
        return result
    }

    private static func code(_ bytes: [UInt8]) -> Int {
        bytes.reduce(0) { $0 << 8 | Int($1) }
    }

    private static func units(_ bytes: [UInt8]) -> [UInt16] {
        var result: [UInt16] = []
        var index = 0
        while index + 1 < bytes.count {
            result.append(UInt16(bytes[index]) << 8 | UInt16(bytes[index + 1]))
            index += 2
        }
        if bytes.count == 1 { result.append(UInt16(bytes[0])) }
        return result
    }

    static func unicodeMap(cmap bytes: [UInt8]) -> [Int: String] {
        var map: [Int: String] = [:]
        let all = tokens(bytes)
        var index = 0
        var mode = ""
        while index < all.count {
            switch all[index] {
            case .word(let word):
                if word == "beginbfchar" || word == "beginbfrange" { mode = word }
                if word == "endbfchar" || word == "endbfrange" { mode = "" }
                index += 1
            case .hex(let source) where mode == "beginbfchar":
                if index + 1 < all.count, case .hex(let target) = all[index + 1] {
                    map[code(source)] = String(decoding: units(target), as: UTF16.self)
                    index += 2
                } else {
                    index += 1
                }
            case .hex(let low) where mode == "beginbfrange":
                guard index + 2 < all.count, case .hex(let high) = all[index + 1] else {
                    index += 1
                    continue
                }
                let first = code(low)
                let last = code(high)
                if case .hex(let target) = all[index + 2] {
                    var start = units(target)
                    if last >= first, last - first < 70000, !start.isEmpty {
                        for value in first...last {
                            map[value] = String(decoding: start, as: UTF16.self)
                            start[start.count - 1] &+= 1
                        }
                    }
                    index += 3
                } else if all[index + 2] == .open {
                    index += 3
                    var value = first
                    while index < all.count, all[index] != .close {
                        if case .hex(let target) = all[index] {
                            map[value] = String(decoding: units(target), as: UTF16.self)
                            value += 1
                        }
                        index += 1
                    }
                    index += 1
                } else {
                    index += 2
                }
            default:
                index += 1
            }
        }
        return map
    }
}
