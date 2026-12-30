// Coordinator for the Outline: builds the sheet and tells the reader whether a paper has one.
import Foundation

@MainActor
final class OutlineCoordinator {
    private let provider: any OutlineProviding
    private let extractor: any TextExtracting

    init(extractor: any TextExtracting) {
        self.extractor = extractor
        provider = CachedOutlineProvider(provider: OutlineChain.make(extractor: extractor))
    }

    init(provider: any OutlineProviding, extractor: any TextExtracting) {
        self.provider = provider
        self.extractor = extractor
    }

    func entries(for paper: PaperHandle) async -> [OutlineEntry] {
        await provider.outline(for: DocumentHandle(paperID: paper.id, fileURL: paper.fileURL))
    }

    func makeSheet(
        paper: PaperHandle,
        currentAnchor: TextAnchor?,
        onSelect: @escaping (TextAnchor) -> Void
    ) -> OutlineSheet {
        OutlineSheet(model: OutlineSheetViewModel(
            paper: paper,
            currentAnchor: currentAnchor,
            provider: provider,
            extractor: extractor,
            onSelect: onSelect
        ))
    }
}
