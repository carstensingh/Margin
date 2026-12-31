// Metadata chain handler that fills a draft from the opened PDF's own title and authors.
import Foundation

struct PDFAttributesMetadataHandler: MetadataSourceHandler {
    let next: (any MetadataSourceHandler)?

    func fill(_ draft: PaperDraft, document: OpenedDocument, doi: String?) async -> PaperDraft {
        guard let title = document.title else {
            return await next?.fill(draft, document: document, doi: doi) ?? draft
        }
        var filled = draft
        filled.title = title
        filled.authors = document.authors
        filled.doi = doi ?? draft.doi
        filled.metadataSource = .pdfAttributes
        return filled
    }
}
