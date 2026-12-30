// Fake extractor that records requested pages and returns scripted page text or a scripted error.
import CoreGraphics
import Foundation
@testable import Margin

actor CountingTextExtractor: TextExtracting {
    private(set) var requestedPages: [Int] = []
    private var failure: ExtractionError?
    private let source: TextSource

    init(source: TextSource = .pdfKit, failure: ExtractionError? = nil) {
        self.source = source
        self.failure = failure
    }

    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        requestedPages.append(page)
        if let failure {
            throw failure
        }
        let block = TextBlock(
            text: "Page \(page) answer \(requestedPages.count)",
            kind: .paragraph,
            bounds: CGRect(x: 10, y: 20, width: 300, height: 40),
            order: 0
        )
        return PageText(pageIndex: page, blocks: [block], source: source)
    }

    func stopFailing() {
        failure = nil
    }
}
