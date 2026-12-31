// First metadata chain handler: fills a draft from Crossref when a DOI exists and the lookup succeeds.
import Foundation
import OSLog

struct CrossrefMetadataHandler: MetadataSourceHandler {
    let next: (any MetadataSourceHandler)?
    private let lookup: any MetadataLookup

    init(lookup: any MetadataLookup, next: (any MetadataSourceHandler)?) {
        self.lookup = lookup
        self.next = next
    }

    func fill(_ draft: PaperDraft, document: OpenedDocument, doi: String?) async -> PaperDraft {
        guard let doi, let found = await metadata(for: doi), let title = found.title, !title.isEmpty else {
            return await next?.fill(draft, document: document, doi: doi) ?? draft
        }
        var filled = draft
        filled.title = title
        if !found.authors.isEmpty {
            filled.authors = found.authors
        }
        filled.journal = found.journal ?? draft.journal
        filled.year = found.year ?? draft.year
        filled.doi = doi
        filled.metadataSource = .crossref
        return filled
    }

    private func metadata(for doi: String) async -> PaperMetadata? {
        do {
            return try await lookup.lookup(doi: doi)
        } catch {
            Logger(subsystem: "com.carstensingh.margin", category: "metadata")
                .info("Crossref lookup fell through: \(String(describing: error), privacy: .private)")
            return nil
        }
    }
}
