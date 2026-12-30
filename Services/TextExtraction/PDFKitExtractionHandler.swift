// Chain handler that extracts pages with a text layer using PDFKit and passes other pages on.
import Foundation
import OSLog

struct PDFKitExtractionHandler: TextExtractionHandler {
    let reader: TextExtractionActor
    let next: (any TextExtractionHandler)?

    func canHandle(page: Int, of document: DocumentHandle) async -> Bool {
        do {
            return try await reader.hasTextLayer(page: page, of: document)
        } catch {
            Logger(subsystem: "com.carstensingh.margin", category: "extraction")
                .error("Text layer check failed for page \(page): \(error)")
            return false
        }
    }

    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        if try await reader.hasTextLayer(page: page, of: document) {
            return try await reader.pdfKitText(page: page, of: document)
        }
        guard let next else { throw ExtractionError.recognitionFailed(page) }
        return try await next.extract(page: page, of: document)
    }
}
