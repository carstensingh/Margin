// Chain handler that recognizes text on pages without a text layer using Vision document recognition.
import Foundation

struct VisionExtractionHandler: TextExtractionHandler {
    let reader: TextExtractionActor
    let next: (any TextExtractionHandler)?

    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        if try await !reader.hasTextLayer(page: page, of: document) {
            return try await reader.visionText(page: page, of: document)
        }
        guard let next else { throw ExtractionError.recognitionFailed(page) }
        return try await next.extract(page: page, of: document)
    }
}
