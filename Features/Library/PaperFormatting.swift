// Display strings for papers: author short forms, metadata lines, file facts, counts and dates.
import Foundation

enum PaperFormatting {
    static func familyName(_ author: String) -> String {
        let trimmed = author.trimmingCharacters(in: .whitespacesAndNewlines)
        if let comma = trimmed.firstIndex(of: ",") {
            return String(trimmed[..<comma]).trimmingCharacters(in: .whitespaces)
        }
        return trimmed.split(separator: " ").last.map(String.init) ?? trimmed
    }

    static func shortAuthors(_ authors: [String]) -> String? {
        let names = authors.map(familyName).filter { !$0.isEmpty }
        switch names.count {
        case 0: return nil
        case 1: return names[0]
        case 2: return "\(names[0]) and \(names[1])"
        default: return "\(names[0]) et al."
        }
    }

    static func familyNames(_ authors: [String]) -> String {
        authors.map(familyName).filter { !$0.isEmpty }.joined(separator: ", ")
    }

    static func cardLine(_ paper: PaperSnapshot) -> String {
        joined([shortAuthors(paper.authors), paper.year.map(String.init)])
    }

    static func listLine(_ paper: PaperSnapshot) -> String {
        joined([shortAuthors(paper.authors), paper.year.map(String.init), paper.journal])
    }

    static func paperCount(_ count: Int) -> String {
        count == 1 ? "1 paper" : "\(count) papers"
    }

    static func shelfCount(_ count: Int) -> String {
        count == 1 ? "1 shelf" : "\(count) shelves"
    }

    static func pageCount(_ count: Int) -> String {
        count == 1 ? "1 page" : "\(count) pages"
    }

    static func fileSize(_ byteCount: Int64) -> String {
        let megabytes = Double(byteCount) / 1_000_000
        if megabytes >= 0.1 {
            return megabytes.formatted(.number.precision(.fractionLength(1)).locale(posix)) + " MB"
        }
        return "\(max(Int((Double(byteCount) / 1_000).rounded()), 1)) KB"
    }

    static func sourceLine(origin: String, facts: PDFFileFacts) -> String {
        joined([origin, fileSize(facts.byteCount), pageCount(facts.pageCount), facts.isScanned ? "scanned" : nil])
    }

    static func fileLine(_ facts: PDFFileFacts) -> String {
        joined(["PDF", fileSize(facts.byteCount), pageCount(facts.pageCount)])
    }

    static func added(_ date: Date, locale: Locale = .autoupdatingCurrent) -> String {
        date.formatted(Date.FormatStyle().day().month(.abbreviated).year().locale(locale))
    }

    static func highlightsButton(_ count: Int) -> String {
        count > 0 ? "Highlights · \(count)" : "Highlights"
    }

    static func removalTitle(highlightCount: Int) -> String {
        switch highlightCount {
        case 0: "Remove this paper?"
        case 1: "Remove this paper and its 1 highlight?"
        default: "Remove this paper and its \(highlightCount) highlights?"
        }
    }

    static func displayFileName(_ storedName: String) -> String {
        storedName.split(separator: "/").last.map(String.init) ?? storedName
    }

    static func authors(fromLines text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    static func authors(fromList text: String) -> [String] {
        text.split(whereSeparator: { $0 == "," || $0 == ";" || $0.isNewline })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    static func cleaned(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static let posix = Locale(identifier: "en_US_POSIX")

    private static func joined(_ parts: [String?]) -> String {
        parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
