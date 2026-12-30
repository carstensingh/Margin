// Fake metadata lookup that records DOIs and returns a scripted result or Crossref error.
import Foundation
@testable import Margin

actor RecordingMetadataLookup: MetadataLookup {
    private(set) var dois: [String] = []
    private var result: Result<PaperMetadata, CrossrefError> = .failure(.offline)

    func script(_ result: Result<PaperMetadata, CrossrefError>) {
        self.result = result
    }

    func lookup(doi: String) async throws -> PaperMetadata {
        dois.append(doi)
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
