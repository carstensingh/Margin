// Chain handler that extracts equation-dense column pages per column and passes other pages on.
import Foundation

struct MathColumnExtractionHandler: TextExtractionHandler {
    let reader: TextExtractionActor
    let next: (any TextExtractionHandler)?

    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        if let text = try await reader.mathColumnText(page: page, of: document) {
            return text
        }
        guard let next else { throw ExtractionError.recognitionFailed(page) }
        return try await next.extract(page: page, of: document)
    }
}
