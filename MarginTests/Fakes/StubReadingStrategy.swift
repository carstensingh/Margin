// Fake reading strategies and a factory that record the positions the reader hands them.
import Foundation
import SwiftUI
@testable import Margin

@MainActor
final class StubReadingStrategy: ReadingViewStrategy {
    let mode: ReadingMode
    private(set) var opened: ReadingPosition?
    private(set) var scrolled: [ReadingPosition] = []
    private(set) var events: ReadingEvents?

    init(mode: ReadingMode) {
        self.mode = mode
    }

    func makeView(paper: PaperHandle, position: ReadingPosition, events: ReadingEvents) -> AnyReadingView {
        opened = position
        self.events = events
        return AnyReadingView(EmptyView())
    }

    func position(from visibleRegion: VisibleRegion) -> ReadingPosition {
        ReadingPosition(pageIndex: visibleRegion.pageIndex, anchor: nil, mode: mode)
    }

    func scroll(to position: ReadingPosition) {
        scrolled.append(position)
    }

    func highlightRects(for anchor: TextAnchor) -> [PageRect] {
        []
    }
}

@MainActor
final class StubStrategyLog {
    private(set) var made: [StubReadingStrategy] = []

    func record(_ strategy: StubReadingStrategy) {
        made.append(strategy)
    }
}

struct StubReadingStrategyFactory: ReadingViewStrategyFactory {
    let log: StubStrategyLog

    @MainActor func make(_ mode: ReadingMode) -> any ReadingViewStrategy {
        let strategy = StubReadingStrategy(mode: mode)
        log.record(strategy)
        return strategy
    }
}

struct StubPaperFiles: PaperFileStoring {
    func store(_ source: URL, as id: PaperID) throws -> String {
        source.lastPathComponent
    }

    func url(for fileName: String) -> URL {
        URL(filePath: "/dev/null/\(fileName)")
    }

    func delete(fileName: String) throws {}
}

struct StubPageCounter: PageCounting {
    var count: Int?

    func pageCount(of url: URL) async -> Int? {
        count
    }
}

struct StubHighlightSectionFinder: HighlightSectionFinding {
    var name: String?

    func section(for anchor: TextAnchor, in document: DocumentHandle) async -> String? {
        name
    }
}

struct StubSectionFinder: BookmarkSectionFinding {
    var name: String?

    func section(for bookmark: BookmarkSnapshot, in document: DocumentHandle) async -> String? {
        name
    }
}
