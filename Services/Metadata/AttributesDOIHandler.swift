// First DOI finder handler: reads the DOI from the PDF's document attributes.
import Foundation
import PDFKit

struct AttributesDOIHandler: DOIFinderHandler {
    let next: (any DOIFinderHandler)?

    func findDOI(in document: DocumentHandle) async -> String? {
        if let doi = attributeDOI(at: document.fileURL) {
            return doi
        }
        return await next?.findDOI(in: document)
    }

    private func attributeDOI(at url: URL) -> String? {
        guard let document = PDFDocument(url: url) else { return nil }
        let attributes = document.documentAttributes ?? [:]
        var candidates = attributes
            .filter { ($0.key.base as? String)?.lowercased() == "doi" }
            .compactMap { $0.value as? String }
        let keys = [
            PDFDocumentAttribute.subjectAttribute,
            PDFDocumentAttribute.keywordsAttribute,
            PDFDocumentAttribute.titleAttribute
        ]
        for key in keys {
            if let text = attributes[key] as? String {
                candidates.append(text)
            } else if let list = attributes[key] as? [String] {
                candidates.append(contentsOf: list)
            }
        }
        return candidates.lazy.compactMap { DOIPattern.firstDOI(in: $0) }.first
    }
}
