// Finds and validates DOI strings in text, including doi.org URLs and DOIs wrapped across lines.
import Foundation

enum DOIPattern {
    private static let joiners: Set<Character> = ["-", "/", "_"]
    private static let prefixes = ["https://doi.org/", "http://doi.org/", "https://dx.doi.org/", "http://dx.doi.org/", "doi:"]
    private static let trailing: Set<Character> = [".", ",", ";", ":", "'", "\"", "]", "}", ">"]

    static func isValid(_ doi: String) -> Bool {
        doi.wholeMatch(of: /10\.\d{4,9}\/\S+/) != nil
    }

    static func normalized(_ text: String) -> String? {
        var doi = text.filter { !$0.isWhitespace }
        if let prefix = prefixes.first(where: { doi.lowercased().hasPrefix($0) }) {
            doi.removeFirst(prefix.count)
        }
        while doi.hasSuffix(".") {
            doi.removeLast()
        }
        return doi.isEmpty ? nil : doi
    }

    static func entered(_ text: String) -> String? {
        normalized(text).flatMap { isValid($0) ? $0 : nil }
    }

    static func firstDOI(in text: String) -> String? {
        let lines = text.components(separatedBy: .newlines)
        for (index, rawLine) in lines.enumerated() {
            let line = (rawLine.removingPercentEncoding ?? rawLine).trimmingCharacters(in: .whitespaces)
            guard let match = line.firstMatch(of: /(?:^|[^\d.])(10\.\d{4,9}\/[^\s"<>]*)/) else { continue }
            var found = String(match.output.1)
            var nextIndex = index + 1
            var reachesLineEnd = match.range.upperBound == line.endIndex
            while reachesLineEnd, let last = found.last, joiners.contains(last), nextIndex < lines.count {
                let nextLine = lines[nextIndex].trimmingCharacters(in: .whitespaces)
                let token = nextLine.prefix { !$0.isWhitespace }
                guard !token.isEmpty else { break }
                found += String(token)
                reachesLineEnd = token.count == nextLine.count
                nextIndex += 1
            }
            let doi = cleaned(found)
            if isValid(doi) { return doi }
        }
        return nil
    }

    private static func cleaned(_ candidate: String) -> String {
        var doi = candidate
        while let last = doi.last {
            if trailing.contains(last) || (last == ")" && !doi.contains("(")) {
                doi.removeLast()
            } else {
                break
            }
        }
        return doi
    }
}
