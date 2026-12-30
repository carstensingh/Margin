// Checks the ReaderLab view model on the fixtures and attaches per-page extraction timings.
import Foundation
import SwiftUI
import Synchronization
import Testing
@testable import ReaderLab

private final class CallCounter: Sendable {
    private let count = Mutex(0)

    var value: Int {
        count.withLock { $0 }
    }

    func increment() {
        count.withLock { $0 += 1 }
    }
}

private struct SlowExtractor: TextExtracting {
    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        if page > 0 {
            try await Task.sleep(for: .milliseconds(200))
        }
        return PageText(pageIndex: page, blocks: [], source: .vision)
    }
}

@MainActor
private final class EventStrategy: ReadingViewStrategy {
    let mode = ReadingMode.reflowed
    private(set) var events: ReadingEvents?

    func makeView(paper: PaperHandle, position: ReadingPosition, events: ReadingEvents) -> AnyReadingView {
        self.events = events
        return AnyReadingView(EmptyView())
    }

    func position(from visibleRegion: VisibleRegion) -> ReadingPosition {
        ReadingPosition(pageIndex: visibleRegion.pageIndex, anchor: nil, mode: mode)
    }

    func scroll(to position: ReadingPosition) {}

    func highlightRects(for anchor: TextAnchor) -> [PageRect] { [] }
}

private struct EventStrategyFactory: ReadingViewStrategyFactory {
    let strategy: EventStrategy

    @MainActor func make(_ mode: ReadingMode) -> any ReadingViewStrategy {
        strategy
    }
}

@MainActor
struct ReaderLabViewModelTests {
    private let cleared = CallCounter()
    private let reported = CallCounter()

    private func makeModel(_ options: LabLaunchOptions = LabLaunchOptions()) -> ReaderLabViewModel {
        let extractor = TextExtractionChain.make()
        return ReaderLabViewModel(
            extractor: extractor,
            strategyFactory: DefaultReadingViewStrategyFactory(extractor: extractor),
            library: LabDocumentLibrary.standard(),
            options: options,
            clearCache: { [cleared] in cleared.increment() },
            writeReport: { [reported] in reported.increment() }
        )
    }

    @Test func startListsTheFixturesAndMeasuresTheFirstPage() async throws {
        let model = makeModel()
        #expect(model.documentLabel == "Choose PDF")
        #expect(model.pageLabel.isEmpty)
        await model.start()
        #expect(model.documents.count == 5)
        #expect(model.selected == model.documents.first)
        #expect(model.documentLabel == "01-two-column-ecology")
        #expect(model.pageLabel == "Page 1 of 14")
        #expect(model.readingView != nil)
        #expect(model.timings.map(\.pageIndex) == [0])
        #expect(model.currentTiming?.outcome == .extracted(.pdfKit))
        #expect(model.totalLabel.hasPrefix("Total "))
        #expect(!model.canStepBack)
        #expect(model.canStepForward)
    }

    @Test func launchOptionsPreselectDocumentModeAndPage() async throws {
        let model = makeModel(LabLaunchOptions(documentIndex: 3, mode: .column, pageIndex: 2))
        await model.start()
        #expect(model.selected?.name == "04-single-column-math")
        #expect(model.mode == .column)
        #expect(model.pageIndex == 2)
        #expect(model.timings.map(\.pageIndex) == [0, 2])
    }

    @Test func theReportOptionWritesTheReportInsteadOfSelecting() async throws {
        let model = makeModel(LabLaunchOptions(writesReport: true))
        await model.start()
        #expect(reported.value == 1)
        #expect(model.selected == nil)
        #expect(!model.isMeasuringAll)
    }

    @Test func aScannedDocumentIsMeasuredThroughVision() async throws {
        let model = makeModel(LabLaunchOptions(documentIndex: 4))
        await model.start()
        #expect(model.currentTiming?.outcome == .extracted(.vision))
        #expect(model.currentTiming?.sourceLabel == "Vision")
    }

    @Test func steppingClampsToTheDocumentAndMeasuresEachPageOnce() async throws {
        let model = makeModel(LabLaunchOptions(documentIndex: 3))
        await model.start()
        await model.step(by: -1)
        #expect(model.pageIndex == 0)
        for offset in [1, -1, 1] {
            await model.step(by: offset)
            try await Task.sleep(for: .milliseconds(300))
        }
        #expect(model.pageIndex == 1)
        #expect(model.timings.map(\.pageIndex) == [0, 1])
        await model.showPage(99)
        #expect(model.pageIndex == 18)
        #expect(!model.canStepForward)
        #expect(model.canStepBack)
    }

    @Test func aLatePositionEventDoesNotOverwriteANewerPageStep() async throws {
        let strategy = EventStrategy()
        let model = ReaderLabViewModel(
            extractor: SlowExtractor(),
            strategyFactory: EventStrategyFactory(strategy: strategy),
            library: LabDocumentLibrary.standard(),
            options: LabLaunchOptions(),
            clearCache: {},
            writeReport: {}
        )
        await model.start()
        let events = try #require(strategy.events)
        func late(_ page: Int) {
            events.onPositionChange(ReadingPosition(pageIndex: page, anchor: nil, mode: .reflowed))
        }

        let stepping = Task { await model.step(by: 3) }
        for _ in 0..<100 where model.pageIndex != 3 {
            try await Task.sleep(for: .milliseconds(5))
        }
        late(1)
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.pageIndex == 3)
        await stepping.value
        #expect(model.pageIndex == 3)

        late(2)
        for _ in 0..<100 where model.pageIndex != 2 {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(model.pageIndex == 2)
    }

    @Test func changingModeRebuildsTheReadingView() async throws {
        let model = makeModel()
        await model.start()
        let first = model.readingViewID
        model.setMode(.reflowed)
        #expect(model.readingViewID == first)
        model.setMode(.column)
        #expect(model.mode == .column)
        #expect(model.readingViewID != first)
    }

    @Test func selectingAnotherDocumentResetsPageAndTimings() async throws {
        let model = makeModel()
        await model.start()
        await model.step(by: 3)
        await model.select(model.documents[1])
        #expect(model.pageIndex == 0)
        #expect(model.timings.map(\.pageIndex) == [0])
        #expect(model.pageLabel == "Page 1 of 9")
    }

    @Test func clearingRemovesTimingsAndClearsTheCache() async throws {
        let model = makeModel()
        await model.start()
        await model.clearCacheAndTimings()
        #expect(model.timings.isEmpty)
        #expect(model.totalLabel.isEmpty)
        #expect(cleared.value == 1)
    }

    @Test func measuringAllPagesRecordsEveryPageAndAttachesTheTimings() async throws {
        let model = makeModel()
        await model.start()
        var lines = ["document,page,source,milliseconds"]
        for document in model.documents {
            await model.select(document)
            await model.measureAllPages()
            #expect(model.timings.map(\.pageIndex) == Array(0..<document.pageCount))
            #expect(model.timings.allSatisfy { $0.outcome != .failed && $0.milliseconds > 0 })
            lines += model.timings.map { "\(document.name),\($0.pageIndex + 1),\($0.sourceLabel),\(String(format: "%.1f", $0.milliseconds))" }
        }
        Attachment.record(Array(lines.joined(separator: "\n").utf8), named: "page-timings.csv")
    }
}
