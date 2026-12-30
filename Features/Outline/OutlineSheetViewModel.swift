// View model for the Outline sheet: a paper's entries, the current section and the jump.
import Foundation
import Observation

@MainActor
@Observable
final class OutlineSheetViewModel {
    private(set) var entries: [OutlineEntry] = []
    private(set) var currentID: Int?
    private(set) var isLoaded = false
    @ObservationIgnored private let paper: PaperHandle
    @ObservationIgnored private let currentAnchor: TextAnchor?
    @ObservationIgnored private let provider: any OutlineProviding
    @ObservationIgnored private let extractor: any TextExtracting
    @ObservationIgnored private let onSelect: (TextAnchor) -> Void

    init(
        paper: PaperHandle,
        currentAnchor: TextAnchor?,
        provider: any OutlineProviding,
        extractor: any TextExtracting,
        onSelect: @escaping (TextAnchor) -> Void
    ) {
        self.paper = paper
        self.currentAnchor = currentAnchor
        self.provider = provider
        self.extractor = extractor
        self.onSelect = onSelect
    }

    func load() async {
        let document = DocumentHandle(paperID: paper.id, fileURL: paper.fileURL)
        entries = await provider.outline(for: document)
        var page: PageText?
        if let currentAnchor {
            page = await OutlineAnchors(extractor: extractor).page(currentAnchor.pageIndex, of: document)
        }
        currentID = OutlineAnchors.currentID(in: entries, at: currentAnchor, page: page)
        isLoaded = true
    }

    func isCurrent(_ entry: OutlineEntry) -> Bool {
        entry.id == currentID
    }

    func isLast(_ entry: OutlineEntry) -> Bool {
        entry.id == entries.last?.id
    }

    func pageLabel(_ entry: OutlineEntry) -> String {
        String(entry.pageIndex + 1)
    }

    func select(_ entry: OutlineEntry) {
        onSelect(entry.anchor ?? TextAnchor(quoted: "", before: "", after: "", pageIndex: entry.pageIndex))
    }
}
