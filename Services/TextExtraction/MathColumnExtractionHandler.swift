// Chain handler that extracts equation-dense column pages per column and passes other pages on.
import Foundation
import OSLog

struct MathColumnExtractionHandler: TextExtractionHandler {
    let reader: TextExtractionActor
    let next: (any TextExtractionHandler)?

    func canHandle(page: Int, of document: DocumentHandle) async -> Bool {
        do {
            return try await reader.mathColumnText(page: page, of: document) != nil
        } catch {
            Logger(subsystem: "com.carstensingh.margin", category: "extraction")
                .error("Math column check failed for page \(page): \(error)")
            return false
        }
    }

    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        if let text = try await reader.mathColumnText(page: page, of: document) {
            return text
        }
        guard let next else { throw ExtractionError.recognitionFailed(page) }
        return try await next.extract(page: page, of: document)
    }
}
