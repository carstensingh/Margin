// Chain handler that extracts pages with a text layer using PDFKit and passes other pages on.
import Foundation

struct PDFKitExtractionHandler: TextExtractionHandler {
    let reader: TextExtractionActor
    let next: (any TextExtractionHandler)?

    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        if try await reader.hasTextLayer(page: page, of: document) {
            return try await reader.pdfKitText(page: page, of: document)
        }
        guard let next else { throw ExtractionError.recognitionFailed(page) }
        return try await next.extract(page: page, of: document)
    }
}
