// Root coordinator owning the root state, the navigation path, store retry and the reader flow.
import Observation
import SwiftUI

enum AppRoute: Hashable {
    case reader(PaperID)
    case highlights(PaperID)
}

enum RootState {
    case library(RepositorySet)
    case storeFailure(PersistenceError)
}

@MainActor
@Observable
final class AppCoordinator: LibraryRouting {
    var path = NavigationPath()
    private(set) var root: RootState
    private(set) var reader: ReaderCoordinator?
    private(set) var highlightsList: HighlightsCoordinator?
    private let container: AppContainer

    init(container: AppContainer) {
        self.container = container
        root = AppCoordinator.rootState(for: container.openStore())
        reader = makeReader()
        highlightsList = makeHighlightsList()
        startLibraryServices()
    }

    func retryStore() {
        root = AppCoordinator.rootState(for: container.openStore())
        reader = makeReader()
        highlightsList = makeHighlightsList()
        startLibraryServices()
    }

    private func startLibraryServices() {
        guard case .library(let repositories) = root else { return }
        container.startSweeping(papers: repositories.papers)
        if AppContainer.isUITesting {
            Task { await UITestSeed.preload(into: repositories) }
        }
    }

    func showReader(_ id: PaperID) {
        path.append(AppRoute.reader(id))
    }

    func showHighlights(_ id: PaperID) {
        path.append(AppRoute.highlights(id))
    }

    func pop() {
        guard !path.isEmpty else { return }
        path.removeLast()
    }

    private func makeReader() -> ReaderCoordinator? {
        guard case .library(let repositories) = root else { return nil }
        let extractor = CachingTextExtractor(wrapping: TextExtractionChain.make(), store: .inCachesDirectory())
        return ReaderCoordinator(
            papers: repositories.papers,
            bookmarks: repositories.bookmarks,
            files: PaperFileStore(),
            extractor: extractor,
            highlights: repositories.highlights,
            close: { [weak self] in self?.pop() }
        )
    }

    private func makeHighlightsList() -> HighlightsCoordinator? {
        guard case .library(let repositories) = root else { return nil }
        return HighlightsCoordinator(
            papers: repositories.papers,
            highlights: repositories.highlights,
            open: { [weak self] paper, highlight in
                self?.reader?.prepare(paper, startingAt: highlight.anchor)
                self?.showReader(paper)
            },
            close: { [weak self] in self?.pop() }
        )
    }

    private static func rootState(for outcome: StoreOutcome) -> RootState {
        do {
            return .library(try outcome.repositories())
        } catch {
            return .storeFailure(error)
        }
    }
}
