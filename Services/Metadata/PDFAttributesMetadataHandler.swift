// Metadata chain handler that fills a draft from the PDF's own title and author attributes.
import Foundation
import OSLog

struct PDFAttributesMetadataHandler: MetadataSourceHandler {
    let next: (any MetadataSourceHandler)?
    private let inspector: any PDFFileInspecting

    init(inspector: any PDFFileInspecting = PDFFileInspector(), next: (any MetadataSourceHandler)?) {
        self.inspector = inspector
        self.next = next
    }

    func fill(_ draft: PaperDraft, document: DocumentHandle, doi: String?) async -> PaperDraft {
        guard let facts = facts(of: document), let title = facts.title else {
            return await next?.fill(draft, document: document, doi: doi) ?? draft
        }
        var filled = draft
        filled.title = title
        filled.authors = facts.authors
        filled.doi = doi ?? draft.doi
        filled.metadataSource = .pdfAttributes
        return filled
    }

    private func facts(of document: DocumentHandle) -> PDFFileFacts? {
        do {
            return try inspector.facts(at: document.fileURL)
        } catch {
            Logger(subsystem: "com.carstensingh.margin", category: "metadata")
                .error("PDF attributes not read: \(String(describing: error), privacy: .public)")
            return nil
        }
    }
}
