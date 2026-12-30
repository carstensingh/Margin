// Builds the outline chain and a provider that remembers each paper's outline.
import Foundation

enum OutlineChain {
    static func make(extractor: any TextExtracting) -> any OutlineHandler {
        PDFOutlineHandler(extractor: extractor, next: HeadingOutlineHandler(extractor: extractor, next: nil))
    }
}

actor CachedOutlineProvider: OutlineProviding {
    private let provider: any OutlineProviding
    private var outlines: [PaperID: [OutlineEntry]] = [:]

    init(provider: any OutlineProviding) {
        self.provider = provider
    }

    func outline(for document: DocumentHandle) async -> [OutlineEntry] {
        if let known = outlines[document.paperID] {
            return known
        }
        let entries = await provider.outline(for: document)
        outlines[document.paperID] = entries
        return entries
    }
}
