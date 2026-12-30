// Replaces private-use code points using the font ToUnicode map first, then the Symbol font table.
import Foundation

enum SymbolFontText {
    private static let greek: [UInt32: String] = {
        let lower = Array("αβχδεφγηιϕκλμνοπθρστυϖωξψζ").map(String.init)
        let upper = Array("ΑΒΧΔΕΦΓΗΙϑΚΛΜΝΟΠΘΡΣΤΥςΩΞΨΖ").map(String.init)
        var table: [UInt32: String] = [:]
        for index in 0..<26 {
            table[0x61 + UInt32(index)] = lower[index]
            table[0x41 + UInt32(index)] = upper[index]
        }
        return table
    }()

    private static let signs: [UInt32: String] = [
        0x22: "∀", 0x24: "∃", 0x27: "∋", 0x2A: "∗", 0x2D: "−", 0x40: "≅", 0x5C: "∴", 0x5E: "⊥", 0x7E: "∼",
        0xA2: "′", 0xA3: "≤", 0xA4: "⁄", 0xA5: "∞", 0xAB: "↔", 0xAC: "←", 0xAD: "↑", 0xAE: "→", 0xAF: "↓",
        0xB0: "°", 0xB1: "±", 0xB2: "″", 0xB3: "≥", 0xB4: "×", 0xB5: "∝", 0xB6: "∂", 0xB7: "•", 0xB8: "÷",
        0xB9: "≠", 0xBA: "≡", 0xBB: "≈", 0xBC: "…", 0xC4: "⊗", 0xC5: "⊕", 0xC6: "∅", 0xC7: "∩", 0xC8: "∪",
        0xC9: "⊃", 0xCA: "⊇", 0xCB: "⊄", 0xCC: "⊂", 0xCD: "⊆", 0xCE: "∈", 0xCF: "∉", 0xD0: "∠", 0xD1: "∇",
        0xD5: "∏", 0xD6: "√", 0xD7: "⋅", 0xD8: "¬", 0xD9: "∧", 0xDA: "∨", 0xDB: "⇔", 0xDC: "⇐", 0xDD: "⇑",
        0xDE: "⇒", 0xDF: "⇓", 0xE0: "◊", 0xE1: "〈", 0xE5: "∑", 0xF1: "〉", 0xF2: "∫"
    ]

    static func isPrivate(_ scalar: Unicode.Scalar) -> Bool {
        (0xE000...0xF8FF).contains(scalar.value)
    }

    static func hasPrivate(_ text: String) -> Bool {
        text.unicodeScalars.contains(where: isPrivate)
    }

    private static func tabled(_ scalar: Unicode.Scalar) -> String? {
        guard (0xF020...0xF0FF).contains(scalar.value) else { return nil }
        let code = scalar.value - 0xF000
        if let mapped = greek[code] ?? signs[code] { return mapped }
        if (0x20...0x7E).contains(code), let plain = Unicode.Scalar(code) { return String(plain) }
        return nil
    }

    static func pageMap(_ glyphs: PageGlyphs) -> [Unicode.Scalar: String] {
        var tiers: [Unicode.Scalar: [Int: Set<String>]] = [:]
        var seen: Set<Int> = []
        for run in glyphs.runs {
            let font = glyphs.fonts[run.font]
            for code in run.codes where seen.insert(run.font << 20 | code).inserted {
                if let decoded = font.unicode[code] {
                    let scalars = Array(decoded.unicodeScalars)
                    if scalars.count == 1, isPrivate(scalars[0]) {
                        tiers[scalars[0], default: [:]][0, default: []].insert(tabled(scalars[0]) ?? "")
                    } else if !hasPrivate(decoded), (0x20...0xFF).contains(code), let key = Unicode.Scalar(0xF000 + code) {
                        tiers[key, default: [:]][2, default: []].insert(decoded)
                    }
                } else if (0x20...0xFF).contains(code), let key = Unicode.Scalar(0xF000 + code) {
                    tiers[key, default: [:]][1, default: []].insert(tabled(key) ?? "")
                }
            }
        }
        var map: [Unicode.Scalar: String] = [:]
        for (key, found) in tiers {
            guard let tier = found.keys.min(), let values = found[tier] else { continue }
            map[key] = values.count == 1 ? values.first : ""
        }
        return map
    }

    static func repaired(_ text: String, symbols: [Unicode.Scalar: String] = [:]) -> String {
        guard hasPrivate(text) else { return text }
        var result = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            guard isPrivate(scalar) else {
                result.append(scalar)
                continue
            }
            let mapped = symbols[scalar] ?? tabled(scalar) ?? ""
            if mapped.isEmpty {
                result.append(scalar)
            } else {
                result.append(contentsOf: mapped.unicodeScalars)
            }
        }
        return String(result)
    }

    static func repaired(_ blocks: [TextBlock], symbols: [Unicode.Scalar: String] = [:]) -> [TextBlock] {
        blocks.map { block in
            var fixed = block
            fixed.text = repaired(block.text, symbols: symbols)
            let readsAsText = block.kind == .paragraph || block.kind == .heading || block.kind == .caption
            if readsAsText, hasPrivate(fixed.text) {
                fixed.kind = .equation
            }
            return fixed
        }
    }
}
