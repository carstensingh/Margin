// Composition root for ReaderLab: wires the extraction chain, caching proxy and strategy factory into the view model.
import Foundation

@MainActor
struct ReaderLabContainer {
    private let cache: CachingTextExtractor
    private let strategyFactory: any ReadingViewStrategyFactory
    private let library: LabDocumentLibrary
    private let options: LabLaunchOptions

    init(
        extractor: any TextExtracting = TextExtractionChain.make(),
        library: LabDocumentLibrary = .standard(),
        store: TextCacheFileStore = .inCachesDirectory(),
        options: LabLaunchOptions = .fromLaunchArguments()
    ) {
        let cache = CachingTextExtractor(wrapping: extractor, store: store)
        self.cache = cache
        self.strategyFactory = DefaultReadingViewStrategyFactory(extractor: cache)
        self.library = library
        self.options = options
    }

    func makeViewModel() -> ReaderLabViewModel {
        let cache = cache
        let runner = LabReportRunner(cache: cache, library: library, outputURL: LabReportRunner.standardOutputURL())
        return ReaderLabViewModel(
            extractor: cache,
            strategyFactory: strategyFactory,
            library: library,
            options: options,
            clearCache: { try await cache.removeAll() },
            writeReport: { try await runner.run() }
        )
    }
}
