// Text extraction seam; handlers form a chain that tries PDFKit before Vision.
import Foundation

protocol TextExtracting: Sendable {
    func extract(page: Int, of document: DocumentHandle) async throws -> PageText
}

protocol TextExtractionHandler: TextExtracting {
    var next: (any TextExtractionHandler)? { get }
    func canHandle(page: Int, of document: DocumentHandle) async -> Bool
}
