// Fake chain handler that records which pages reach it and returns empty Vision page text.
import Foundation
@testable import ReaderLab

actor ExtractionPageLog {
    private(set) var pages: [Int] = []

    func record(_ page: Int) {
        pages.append(page)
    }
}

struct RecordingExtractionHandler: TextExtractionHandler {
    let log = ExtractionPageLog()
    let next: (any TextExtractionHandler)? = nil

    func canHandle(page: Int, of document: DocumentHandle) async -> Bool {
        true
    }

    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        await log.record(page)
        return PageText(pageIndex: page, blocks: [], source: .vision)
    }
}
