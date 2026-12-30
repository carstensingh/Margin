// View model of the highlights list: one paper's highlights, the color filter, removal and copy.
import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class HighlightsViewModel {
    private(set) var title = ""
    private(set) var all: [HighlightSnapshot] = []
    private(set) var failure: UserMessage?
    var filter: HighlightColor?

    @ObservationIgnored private let paperID: PaperID
    @ObservationIgnored private let papers: any PaperRepository
    @ObservationIgnored private let highlights: any HighlightRepository
    @ObservationIgnored private let open: @MainActor (HighlightSnapshot) -> Void
    @ObservationIgnored private let close: @MainActor () -> Void
    @ObservationIgnored private let copy: @MainActor (String) -> Void
    @ObservationIgnored private let logger = Logger(subsystem: "com.carstensingh.margin", category: "highlights")

    init(
        paperID: PaperID,
        papers: any PaperRepository,
        highlights: any HighlightRepository,
        open: @escaping @MainActor (HighlightSnapshot) -> Void,
        close: @escaping @MainActor () -> Void,
        copy: @escaping @MainActor (String) -> Void
    ) {
        self.paperID = paperID
        self.papers = papers
        self.highlights = highlights
        self.open = open
        self.close = close
        self.copy = copy
    }

    var rows: [HighlightSnapshot] {
        guard let filter else { return all }
        return all.filter { $0.color == filter }
    }

    func meta(_ highlight: HighlightSnapshot) -> String {
        HighlightFormatting.meta(highlight)
    }

    func load() async {
        do {
            title = try await papers.paper(paperID)?.title ?? ""
            all = HighlightFormatting.sorted(try await highlights.highlights(for: paperID))
        } catch {
            logger.error("Highlights could not be loaded: \(error)")
            failure = UserMessage(title: "Highlights can't be shown", detail: nil)
        }
    }

    func observe() async {
        await load()
        for await _ in highlights.changes {
            await load()
        }
    }

    func choose(_ color: HighlightColor?) {
        filter = color
    }

    func select(_ highlight: HighlightSnapshot) {
        open(highlight)
    }

    func leave() {
        close()
    }

    func copyAll() {
        copy(HighlightFormatting.plainText(rows))
    }

    func remove(_ id: HighlightID) async {
        do {
            try await highlights.delete(id)
            all.removeAll { $0.id == id }
        } catch {
            logger.error("Highlight could not be removed: \(error)")
            failure = UserMessage(title: "Highlight can't be removed", detail: nil)
        }
    }

    func dismissFailure() {
        failure = nil
    }
}
