// Second DOI finder handler: scans the first page's text for a DOI.
import Foundation
import PDFKit

struct FirstPageDOIHandler: PDFDOIHandler {
    let next: (any DOIFinderHandler)?

    func doi(in pdf: PDFDocument) -> String? {
        pdf.page(at: 0)?.string.flatMap { DOIPattern.firstDOI(in: $0) }
    }
}
