// Root coordinator owning the root state, the navigation path, store retry and the feature coordinators.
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
    private(set) var library: LibraryCoordinator?
    private(set) var reader: ReaderCoordinator?
    private(set) var highlightsList: HighlightsCoordinator?
    private let container: AppContainer

    init(container: AppContainer) {
        self.container = container
        root = AppCoordinator.rootState(for: container.openStore())
        library = makeLibrary()
        reader = makeReader()
        highlightsList = makeHighlightsList()
        startLibraryServices()
    }

    func retryStore() {
        root = AppCoordinator.rootState(for: container.openStore())
        library = makeLibrary()
        reader = makeReader()
        highlightsList = makeHighlightsList()
        startLibraryServices()
    }

    private func startLibraryServices() {
        guard case .library(let repositories) = root else { return }
        container.startSweeping(papers: repositories.papers)
        #if DEBUG
        if AppContainer.isUITesting {
            let locations = container.locations
            Task { await UITestSeed.preload(into: repositories, locations: locations) }
        }
        #endif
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

    private func makeLibrary() -> LibraryCoordinator? {
        guard case .library(let repositories) = root else { return nil }
        let locations = container.locations
        let fileStore = PaperFileStore(directory: locations.papersDirectory)
        let inspector = PDFFileInspector()
        let inbox = ImportInbox(directory: locations.inboxDirectory)
        let isUnderTest = AppContainer.isRunningTests || AppContainer.isUITesting
        let lookup = isUnderTest ? nil : MetadataChain.liveLookup()
        let lookups = MetadataLookupTasks()
        let services = LibraryServices(
            repositories: repositories,
            importer: FileImportService.live(
                papers: repositories.papers,
                fileStore: fileStore,
                inspector: inspector,
                inbox: inbox,
                lookup: lookup,
                lookups: lookups
            ),
            metadata: MetadataChain.sources(lookup: lookup),
            inspector: inspector,
            fileStore: fileStore,
            inbox: inbox,
            settings: AppSettings(suiteName: locations.defaultsSuiteName),
            shelfPreferences: ShelfPreferences(suiteName: locations.defaultsSuiteName),
            textCache: TextCacheFileStore(root: locations.textCacheRoot),
            lookups: lookups
        )
        return LibraryCoordinator(services: services, router: self)
    }

    private func makeReader() -> ReaderCoordinator? {
        guard case .library(let repositories) = root else { return nil }
        let locations = container.locations
        let extractor = CachingTextExtractor(
            wrapping: TextExtractionChain.make(),
            store: TextCacheFileStore(root: locations.textCacheRoot)
        )
        return ReaderCoordinator(
            papers: repositories.papers,
            bookmarks: repositories.bookmarks,
            files: PaperFileStore(directory: locations.papersDirectory),
            extractor: extractor,
            highlights: repositories.highlights,
            preferences: AppSettings(suiteName: locations.defaultsSuiteName),
            lastPositions: container.lastPositions,
            colors: DefaultsHighlightColorMemory(suiteName: locations.defaultsSuiteName),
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
