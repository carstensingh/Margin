// Second DOI finder handler: scans the first page's text for a DOI.
import Foundation
import PDFKit

struct FirstPageDOIHandler: DOIFinderHandler {
    let next: (any DOIFinderHandler)?

    func findDOI(in document: DocumentHandle) async -> String? {
        if let text = PDFDocument(url: document.fileURL)?.page(at: 0)?.string,
           let doi = DOIPattern.firstDOI(in: text) {
            return doi
        }
        return await next?.findDOI(in: document)
    }
}
