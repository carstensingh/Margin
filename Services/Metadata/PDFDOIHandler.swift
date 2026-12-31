// DOI finder handlers that read an opened PDF, so the chain opens the file once.
import Foundation
import PDFKit

protocol PDFDOIHandler: DOIFinderHandler {
    func doi(in pdf: PDFDocument) -> String?
}

extension PDFDOIHandler {
    func findDOI(in document: DocumentHandle) async -> String? {
        guard let pdf = PDFDocument(url: document.fileURL) else {
            return await next?.findDOI(in: document)
        }
        return findDOI(in: pdf)
    }

    func findDOI(in pdf: PDFDocument) -> String? {
        doi(in: pdf) ?? (next as? any PDFDOIHandler)?.findDOI(in: pdf)
    }
}
