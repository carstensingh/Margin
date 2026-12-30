// Observable state of the column view: current page, column regions, page image and stepping.
import CoreGraphics
import Foundation
import Observation
import OSLog

struct ColumnMark: Equatable, Sendable, Identifiable {
    var id: HighlightID
    var color: HighlightColor
    var rects: [CGRect]
}

@MainActor
@Observable
final class ColumnReadingModel {
    enum Landing: Sendable {
        case first
        case last
        case anchor(TextAnchor?)
    }

    let paper: PaperHandle
    private(set) var pageIndex: Int
    private(set) var regionIndex = 0
    private(set) var regions: [ColumnRegion] = []
    private(set) var pageSize: CGSize = .zero
    private(set) var pageImage: CGImage?
    private(set) var pageFailed = false
    private(set) var focus: CGRect?
    private(set) var pageText: PageText?
    private(set) var stepCount = 0
    private(set) var marks: [ColumnMark] = []
    private(set) var selectedRects: [CGRect] = []
    let highlights: ReadingHighlights

    @ObservationIgnored private let extractor: any TextExtracting
    @ObservationIgnored private let renderer: PageImageRenderer
    @ObservationIgnored private let events: ReadingEvents
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private let anchors = TextAnchorService()
    @ObservationIgnored private var selectionStart: CGPoint?
    @ObservationIgnored private var selectionToken = 0
    @ObservationIgnored private var selectedAnchor: TextAnchor?
    @ObservationIgnored private var imageFrame = CGRect.zero
    @ObservationIgnored private var imageScale: CGFloat = 1
    @ObservationIgnored private let logger = Logger(subsystem: "com.carstensingh.margin", category: "reader")

    init(paper: PaperHandle, extractor: any TextExtracting, renderer: PageImageRenderer, events: ReadingEvents, highlights: ReadingHighlights = ReadingHighlights()) {
        self.highlights = highlights
        self.paper = paper
        self.extractor = extractor
        self.renderer = renderer
        self.events = events
        self.pageIndex = 0
    }

    var region: ColumnRegion? {
        regions.indices.contains(regionIndex) ? regions[regionIndex] : nil
    }

    var stepLabel: String? {
        if regionIndex + 1 < regions.count { return "Next column" }
        return pageIndex + 1 < paper.pageCount ? "Next page" : nil
    }

    var regionText: String {
        guard let region, let pageText else { return "" }
        return pageText.blocks
            .filter { $0.order >= region.firstOrder && $0.order <= region.lastOrder && $0.kind != .other }
            .map(\.text)
            .joined(separator: "\n")
    }

    func show(_ position: ReadingPosition) {
        let page = min(max(position.pageIndex, 0), max(paper.pageCount - 1, 0))
        if page == pageIndex, let pageText {
            regionIndex = regionIndex(for: position.anchor, in: pageText)
            focus = block(for: position.anchor, in: pageText)?.bounds
            stepCount += 1
            reportPosition()
        } else {
            open(page: page, landing: .anchor(position.anchor))
        }
    }

    func stepForward() {
        if regionIndex + 1 < regions.count {
            regionIndex += 1
            focus = nil
            stepCount += 1
            reportPosition()
        } else if pageIndex + 1 < paper.pageCount {
            open(page: pageIndex + 1, landing: .first)
        }
    }

    func stepBackward() {
        if regionIndex > 0 {
            regionIndex -= 1
            focus = nil
            stepCount += 1
            reportPosition()
        } else if pageIndex > 0 {
            open(page: pageIndex - 1, landing: .last)
        }
    }

    func position(from visible: VisibleRegion) -> ReadingPosition {
        guard visible.pageIndex == pageIndex, let pageText else {
            return ReadingPosition(pageIndex: visible.pageIndex, anchor: nil, mode: .column)
        }
        let block = pageText.blocks
            .sorted { $0.order < $1.order }
            .first { $0.kind != .other && $0.bounds.intersects(visible.rect) }
        let anchor = block.map { anchors.anchor(forStartOf: $0.text, pageIndex: pageIndex) }
        return ReadingPosition(pageIndex: pageIndex, anchor: anchor, mode: .column)
    }

    var selectionSource: String {
        "column-page-\(pageIndex)"
    }

    func refreshMarks() async {
        let page = pageIndex
        guard let pageText else {
            marks = []
            return
        }
        var found: [ColumnMark] = []
        for mark in highlights.marks where mark.anchor.pageIndex == page {
            var rects = await renderer.rects(of: mark.anchor, page: page, of: paper.fileURL)
            if rects.isEmpty, let index = anchors.blockIndex(of: mark.anchor, in: pageText) {
                rects = [TextAnchorService.readable(pageText)[index].bounds]
            }
            if !rects.isEmpty {
                found.append(ColumnMark(id: mark.id, color: mark.color, rects: rects))
            }
        }
        guard page == pageIndex else { return }
        marks = found
    }

    func beginSelection(at point: CGPoint) async {
        selectionStart = point
        await select(from: point, to: nil)
    }

    func extendSelection(to point: CGPoint) async {
        guard let selectionStart else { return }
        await select(from: selectionStart, to: point)
    }

    func clearSelection() {
        selectionToken += 1
        selectionStart = nil
        selectedAnchor = nil
        selectedRects = []
        highlights.deselect(source: selectionSource)
    }

    func selectionDropped() {
        guard !selectedRects.isEmpty, highlights.selection?.source != selectionSource else { return }
        selectionToken += 1
        selectionStart = nil
        selectedAnchor = nil
        selectedRects = []
    }

    func layoutChanged(imageFrame: CGRect, scale: CGFloat) {
        self.imageFrame = imageFrame
        imageScale = scale
        publishSelection()
    }

    private func select(from start: CGPoint, to end: CGPoint?) async {
        selectionToken += 1
        let token = selectionToken
        let page = pageIndex
        var picked = await renderer.selection(page: page, of: paper.fileURL, from: start, to: end)
        guard token == selectionToken, page == pageIndex else { return }
        if picked == nil {
            picked = blockSelection(from: start, to: end ?? start)
        }
        guard let picked, let pageText else { return }
        selectedRects = picked.rects
        let anchor = anchors.anchor(quoting: picked.text, on: pageText)
        selectedAnchor = anchor
        publishSelection()
        events.onSelection(anchor)
    }

    private func blockSelection(from start: CGPoint, to end: CGPoint) -> PageSelection? {
        guard let pageText else { return nil }
        let blocks = TextAnchorService.readable(pageText)
        guard
            let first = blocks.firstIndex(where: { $0.bounds.contains(start) }),
            let last = blocks.firstIndex(where: { $0.bounds.contains(end) })
        else { return nil }
        let chosen = blocks[min(first, last)...max(first, last)]
        return PageSelection(text: chosen.map(\.text).joined(separator: " "), rects: chosen.map(\.bounds))
    }

    private func publishSelection() {
        guard let selectedAnchor, !selectedRects.isEmpty, imageFrame.width > 0 else { return }
        let union = selectedRects.reduce(CGRect.null) { $0.union($1) }
        let frame = CGRect(
            x: imageFrame.minX + union.minX * imageScale,
            y: imageFrame.minY + (pageSize.height - union.maxY) * imageScale,
            width: union.width * imageScale,
            height: union.height * imageScale
        )
        highlights.select(ReadingSelection(source: selectionSource, anchor: selectedAnchor, frame: frame))
    }

    func highlightRects(for anchor: TextAnchor) -> [PageRect] {
        guard anchor.pageIndex == pageIndex, let pageText else { return [] }
        return pageText.blocks
            .filter { anchors.matches(anchor, text: $0.text) }
            .map { PageRect(pageIndex: pageIndex, rect: $0.bounds) }
    }

    private func open(page: Int, landing: Landing) {
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            await self?.load(page: page, landing: landing)
        }
    }

    private func load(page: Int, landing: Landing) async {
        var text: PageText?
        do {
            text = try await extractor.extract(page: page, of: DocumentHandle(paperID: paper.id, fileURL: paper.fileURL))
        } catch {
            logger.error("Column text for page \(page) unavailable: \(error)")
        }
        let size = await renderer.pageSize(page, of: paper.fileURL) ?? .zero
        let whole = ColumnRegion(bounds: CGRect(origin: .zero, size: size), firstOrder: 0, lastOrder: 0)
        let found = text.map { ColumnRegionClustering().regions(for: $0, pageSize: size) } ?? [whole]
        let density = Self.pixelsPerPoint(for: found)
        guard !Task.isCancelled else { return }
        let image = await renderer.image(page: page, of: paper.fileURL, region: nil, background: .paper, pixelsPerPoint: density, maxPixels: 3600)
        guard !Task.isCancelled else { return }
        clearSelection()
        pageIndex = page
        pageText = text
        marks = []
        pageSize = size
        pageImage = image
        pageFailed = image == nil
        regions = found
        focus = nil
        switch landing {
        case .first:
            regionIndex = 0
        case .last:
            regionIndex = max(regions.count - 1, 0)
        case .anchor(let anchor):
            regionIndex = text.map { regionIndex(for: anchor, in: $0) } ?? 0
            focus = text.flatMap { block(for: anchor, in: $0) }?.bounds
        }
        stepCount += 1
        reportPosition()
    }

    static func pixelsPerPoint(for regions: [ColumnRegion], displayWidth: CGFloat = 340, displayScale: CGFloat = 3) -> CGFloat {
        let narrowest = regions.map(\.bounds.width).filter { $0 > 1 }.min() ?? displayWidth
        return min(6, max(1, displayScale * displayWidth / narrowest))
    }

    private func block(for anchor: TextAnchor?, in text: PageText) -> TextBlock? {
        guard let anchor else { return nil }
        return text.blocks.first { $0.kind != .other && anchors.matches(anchor, text: $0.text) }
    }

    private func regionIndex(for anchor: TextAnchor?, in text: PageText) -> Int {
        guard let block = block(for: anchor, in: text) else { return 0 }
        return regions.firstIndex { block.order >= $0.firstOrder && block.order <= $0.lastOrder } ?? 0
    }

    private func reportPosition() {
        guard let region else { return }
        let readable = pageText?.blocks.filter { $0.kind != .other } ?? []
        let focused = focus.flatMap { focus in readable.first { $0.bounds == focus } }
        let block = focused ?? readable.first { $0.order >= region.firstOrder }
        let anchor = block.map { anchors.anchor(forStartOf: $0.text, pageIndex: pageIndex) }
        events.onPositionChange(ReadingPosition(pageIndex: pageIndex, anchor: anchor, mode: .column))
    }
}
