// Fake metadata lookup that records DOIs and returns a scripted result or Crossref error.
import Foundation
@testable import Margin

actor RecordingMetadataLookup: MetadataLookup {
    private(set) var dois: [String] = []
    private var result: Result<PaperMetadata, CrossrefError> = .failure(.offline)

    func script(_ result: Result<PaperMetadata, CrossrefError>) {
        self.result = result
    }

    private var isHeld = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func hold() {
        isHeld = true
    }

    func release() {
        isHeld = false
        waiting.forEach { $0.resume() }
        waiting = []
    }

    func lookup(doi: String) async throws -> PaperMetadata {
        dois.append(doi)
        if isHeld {
            await withCheckedContinuation { waiting.append($0) }
        }
        return try result.get()
    }
}

extension PaperMetadata {
    static let kelp = PaperMetadata(
        title: "Kelp forest collapse and urchin barrens",
        authors: ["Scott D. Ling", "Craig R. Johnson"],
        journal: "Nature",
        year: 2024,
        source: .crossref
    )
}
