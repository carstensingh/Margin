// Adapter from a Crossref work record to the app's paper metadata value.
import Foundation

struct CrossrefRecordAdapter: CrossrefRecordAdapting {
    func metadata(from record: CrossrefWork) -> PaperMetadata {
        PaperMetadata(
            title: firstText(in: record.title),
            authors: (record.author ?? []).compactMap(name),
            journal: firstText(in: record.containerTitle),
            year: record.issued?.dateParts?.first?.first ?? nil,
            source: .crossref
        )
    }

    private func name(of author: CrossrefAuthor) -> String? {
        let parts = [author.given, author.family].compactMap(plain)
        if !parts.isEmpty {
            return parts.joined(separator: " ")
        }
        return plain(author.name)
    }

    private func firstText(in values: [String]?) -> String? {
        (values ?? []).lazy.compactMap(plain).first
    }

    private func plain(_ value: String?) -> String? {
        guard let value else { return nil }
        let text = value
            .replacing(/<[^>]+>/, with: "")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        return text.isEmpty ? nil : text
    }
}
