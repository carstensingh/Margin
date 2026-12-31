// Reads and compares the printed labels of figures, tables and equations, such as "Fig. 2".
import Foundation

enum ReferenceLabel {
    static func matches(caption: String, mention: ReferenceMention) -> Bool {
        let number = (mention.label.split(separator: " ").last.map(String.init) ?? "").lowercased()
        guard !number.isEmpty else { return false }
        let head = String(caption.prefix(48)).lowercased().filter { !$0.isWhitespace }
        let words = mention.kind == .table ? ["table"] : ["figure", "fig.", "fig"]
        let roman = number.allSatisfy { "ivxl".contains($0) }
        return words.contains { word in
            guard head.hasPrefix(word + number) else { return false }
            guard let next = head.dropFirst(word.count + number.count).first else { return true }
            return !next.isNumber && !(roman && "ivxl".contains(next))
        }
    }

    static func label(ofCaption caption: String) -> String? {
        let pattern = #/^\s*(?<word>F\s?I\s?G\s?U\s?R\s?E|F\s?I\s?G\s?\.?|T\s?A\s?B\s?L\s?E)\s*(?<number>S?\d+|[IVXL]+\b)/#.ignoresCase()
        guard let match = caption.prefix(48).firstMatch(of: pattern) else { return nil }
        let name = match.output.word.lowercased().hasPrefix("t") ? "Table" : "Figure"
        return name + " " + match.output.number
    }

    static func equationNumber(in text: String) -> String? {
        let pattern = #/(?:^|\s)\((?<number>\d+(\.\d+)*[a-z]?)\)(?=\s|$)/#
        return text.matches(of: pattern).last.map { String($0.output.number) }
    }
}
