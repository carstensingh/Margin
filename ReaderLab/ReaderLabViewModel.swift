// View model for the ReaderLab screen: document choice, reading mode, page stepping and extraction timings.
import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class ReaderLabViewModel {
    private(set) var documents: [LabDocument] = []
    private(set) var selected: LabDocument?
    private(set) var mode: ReadingMode = .reflowed
    private(set) var pageIndex = 0
    private(set) var timings: [PageTiming] = []
    private(set) var readingView: AnyReadingView?
    private(set) var readingViewID = UUID()
    private(set) var isMeasuringAll = false
    var isImporterPresented = false

    @ObservationIgnored private let extractor: any TextExtracting
    @ObservationIgnored private let strategyFactory: any ReadingViewStrategyFactory
    @ObservationIgnored private let library: LabDocumentLibrary
    @ObservationIgnored private let options: LabLaunchOptions
    @ObservationIgnored private let clearCache: @Sendable () async throws -> Void
    @ObservationIgnored private let writeReport: @Sendable () async throws -> Void
    @ObservationIgnored private var strategy: (any ReadingViewStrategy)?
    @ObservationIgnored private var stepSequence = 0
    @ObservationIgnored private var settlingPage: Int?
    @ObservationIgnored private let logger = Logger(subsystem: "com.carstensingh.margin.readerlab", category: "ReaderLab")

    init(
        extractor: any TextExtracting,
        strategyFactory: any ReadingViewStrategyFactory,
        library: LabDocumentLibrary,
        options: LabLaunchOptions,
        clearCache: @escaping @Sendable () async throws -> Void,
        writeReport: @escaping @Sendable () async throws -> Void
    ) {
        self.extractor = extractor
        self.strategyFactory = strategyFactory
        self.library = library
        self.options = options
        self.clearCache = clearCache
        self.writeReport = writeReport
    }

    var documentLabel: String {
        selected?.name ?? "Choose PDF"
    }

    var pageLabel: String {
        guard let selected else { return "" }
        return "Page \(pageIndex + 1) of \(selected.pageCount)"
    }

    var currentTiming: PageTiming? {
        timings.first { $0.pageIndex == pageIndex }
    }

    var totalLabel: String {
        guard !timings.isEmpty else { return "" }
        let total = timings.reduce(0) { $0 + $1.milliseconds }
        return String(format: "Total %.0f ms", total)
    }

    var canStepBack: Bool {
        selected != nil && pageIndex > 0
    }

    var canStepForward: Bool {
        guard let selected else { return false }
        return pageIndex < selected.pageCount - 1
    }

    func start() async {
        guard documents.isEmpty else { return }
        do {
            documents = try library.bundledDocuments()
        } catch {
            logger.error("Listing bundled fixtures failed: \(error)")
        }
        if options.writesReport {
            await runReport()
            return
        }
        if let mode = options.mode {
            self.mode = mode
        }
        let index = options.documentIndex ?? 0
        guard selected == nil, documents.indices.contains(index) else { return }
        await select(documents[index])
        if let page = options.pageIndex {
            await showPage(page)
        }
    }

    private func runReport() async {
        isMeasuringAll = true
        defer { isMeasuringAll = false }
        do {
            try await writeReport()
        } catch {
            logger.error("Writing the measurement report failed: \(error)")
        }
    }

    func select(_ document: LabDocument) async {
        selected = document
        stepSequence += 1
        settlingPage = nil
        pageIndex = 0
        timings = []
        rebuildReadingView()
        await measure(page: 0, of: document)
    }

    func importDocument(_ result: Result<URL, any Error>) async {
        do {
            let document = try library.importDocument(from: try result.get())
            documents.append(document)
            await select(document)
        } catch {
            logger.error("Importing a PDF failed: \(error)")
        }
    }

    func setMode(_ newMode: ReadingMode) {
        guard newMode != mode else { return }
        mode = newMode
        rebuildReadingView()
    }

    func step(by offset: Int) async {
        guard let selected else { return }
        let target = min(max(pageIndex + offset, 0), selected.pageCount - 1)
        guard target != pageIndex else { return }
        stepSequence += 1
        let sequence = stepSequence
        settlingPage = target
        pageIndex = target
        strategy?.scroll(to: currentPosition)
        await measureIfNeeded(page: target, of: selected)
        if sequence == stepSequence {
            settlingPage = nil
        }
    }

    func showPage(_ index: Int) async {
        await step(by: index - pageIndex)
    }

    func measureAllPages() async {
        guard let document = selected, !isMeasuringAll else { return }
        isMeasuringAll = true
        defer { isMeasuringAll = false }
        for page in 0..<document.pageCount {
            guard selected == document else { return }
            await measure(page: page, of: document)
        }
    }

    func clearCacheAndTimings() async {
        do {
            try await clearCache()
        } catch {
            logger.error("Clearing the text cache failed: \(error)")
        }
        timings = []
    }

    private var currentPosition: ReadingPosition {
        ReadingPosition(pageIndex: pageIndex, anchor: nil, mode: mode)
    }

    private func rebuildReadingView() {
        guard let selected else {
            strategy = nil
            readingView = nil
            return
        }
        let newStrategy = strategyFactory.make(mode)
        strategy = newStrategy
        readingView = newStrategy.makeView(paper: selected.paperHandle, position: currentPosition, events: readingEvents(for: selected))
        readingViewID = UUID()
    }

    private func readingEvents(for document: LabDocument) -> ReadingEvents {
        ReadingEvents(
            onSelection: { _ in },
            onReferenceMention: { _ in },
            onPositionChange: { [weak self] position in
                Task { @MainActor in
                    await self?.strategyMoved(to: position, in: document)
                }
            }
        )
    }

    private func strategyMoved(to position: ReadingPosition, in document: LabDocument) async {
        guard selected == document, position.pageIndex != pageIndex else { return }
        guard (0..<document.pageCount).contains(position.pageIndex) else { return }
        guard settlingPage == nil else { return }
        pageIndex = position.pageIndex
        await measureIfNeeded(page: position.pageIndex, of: document)
    }

    private func measureIfNeeded(page: Int, of document: LabDocument) async {
        guard !timings.contains(where: { $0.pageIndex == page }) else { return }
        await measure(page: page, of: document)
    }

    private func measure(page: Int, of document: LabDocument) async {
        let clock = ContinuousClock()
        let start = clock.now
        let outcome: PageTiming.Outcome
        do {
            outcome = .extracted(try await extractor.extract(page: page, of: document.documentHandle).source)
        } catch {
            logger.error("Extracting page \(page) failed: \(error)")
            outcome = .failed
        }
        let elapsed = start.duration(to: clock.now).components
        let milliseconds = Double(elapsed.seconds) * 1_000 + Double(elapsed.attoseconds) / 1e15
        guard selected == document else { return }
        timings.removeAll { $0.pageIndex == page }
        timings.append(PageTiming(pageIndex: page, outcome: outcome, milliseconds: milliseconds))
        timings.sort { $0.pageIndex < $1.pageIndex }
    }
}
