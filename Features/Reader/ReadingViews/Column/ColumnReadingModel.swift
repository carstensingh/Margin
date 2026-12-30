// Observable state of the column view: current page, column regions, page image and stepping.
import CoreGraphics
import Foundation
import Observation
import OSLog

struct ColumnMark: Equatable, Sendable, Identifiable {
    var id: HighlightID
    var color: HighlightColor
    var rects: [CGRect]
    var quoted = ""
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
    @ObservationIgnored private var landed: TextAnchor?
    @ObservationIgnored private var scrolled: TextAnchor?
    @ObservationIgnored private var dragFixed: CGPoint?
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

    var previousLabel: String? {
        if regionIndex > 0 { return "Previous column" }
        return pageIndex > 0 ? "Previous page" : nil
    }

    var regionText: String {
        guard let region, let pageText else { return "" }
        let inside = pageText.blocks.filter { $0.order >= region.firstOrder && $0.order <= region.lastOrder }
        let readable = inside.filter { $0.kind != .other }
        return (readable.isEmpty ? inside : readable).map(\.text).joined(separator: "\n")
    }

    func show(_ position: ReadingPosition) {
        let page = min(max(position.pageIndex, 0), max(paper.pageCount - 1, 0))
        if page == pageIndex, let pageText {
            regionIndex = regionIndex(for: position.anchor, in: pageText)
            focus = focus(for: position.anchor, in: pageText)
            landed = position.anchor
            scrolled = nil
            landOnPendingFocus()
            stepCount += 1
            reportPosition()
        } else {
            open(page: page, landing: .anchor(position.anchor))
        }
    }

    func stepForward() {
        highlights.onLeftLanding()
        if regionIndex + 1 < regions.count {
            regionIndex += 1
            focus = nil
            landed = nil
            scrolled = nil
            stepCount += 1
            reportPosition()
        } else if pageIndex + 1 < paper.pageCount {
            open(page: pageIndex + 1, landing: .first)
        }
    }

    func stepBackward() {
        highlights.onLeftLanding()
        if regionIndex > 0 {
            regionIndex -= 1
            focus = nil
            landed = nil
            scrolled = nil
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
        let here = TextAnchorService.flowed(pageText)
        var neighbors: [Int: String] = [:]
        let headings = pageText.blocks.filter { $0.kind == .heading }.map(\.bounds)
        for mark in highlights.marks where mark.anchor.pageIndex == page || mark.anchor.pageIndex == page - 1 {
            var shown: TextAnchor? = mark.anchor.pageIndex == page ? mark.anchor : nil
            var rects: [CGRect] = []
            if let whole = shown {
                rects = await drawnRects(of: whole, in: pageText)
            }
            if rects.isEmpty {
                let other = mark.anchor.pageIndex == page ? page + 1 : page - 1
                if neighbors[other] == nil {
                    let text = try? await extractor.extract(page: other, of: DocumentHandle(paperID: paper.id, fileURL: paper.fileURL))
                    neighbors[other] = text.map(TextAnchorService.flowed) ?? ""
                }
                let parts = mark.anchor.pageIndex == page
                    ? anchors.split(mark.anchor, across: here, and: neighbors[other] ?? "")
                    : anchors.split(mark.anchor, across: neighbors[other] ?? "", and: here)
                shown = mark.anchor.pageIndex == page ? parts?.head : parts?.tail
                if let part = shown {
                    rects = await drawnRects(of: part, in: pageText)
                }
            }
            rects.removeAll { rect in headings.contains { $0.contains(CGPoint(x: rect.midX, y: rect.midY)) } }
            if !rects.isEmpty {
                found.append(ColumnMark(id: mark.id, color: mark.color, rects: rects, quoted: mark.anchor.quoted))
            }
        }
        guard page == pageIndex else { return }
        marks = found
    }

    private func drawnRects(of anchor: TextAnchor, in text: PageText) async -> [CGRect] {
        let drawn = await renderer.rects(of: anchor, page: text.pageIndex, of: paper.fileURL)
        guard drawn.isEmpty else { return drawn }
        return anchors.estimatedRects(of: anchor, in: text)
    }

    var marksSummary: String {
        guard let region else { return "" }
        return marks.filter { mark in mark.rects.contains { $0.intersects(region.bounds) } }
            .map { "\($0.color.rawValue.capitalized) highlight: \($0.quoted)" }
            .joined(separator: ". ")
    }

    func beginSelection(at point: CGPoint) async {
        selectionStart = point
        await select(from: point, to: nil)
    }

    func extendSelection(to point: CGPoint) async {
        guard let selectionStart else { return }
        await select(from: selectionStart, to: point)
    }

    func moveSelectionStart(to point: CGPoint) async {
        guard let last = selectedRects.last else { return }
        let fixed = dragFixed ?? CGPoint(x: last.maxX - 1, y: last.midY)
        dragFixed = fixed
        await select(from: point, to: fixed)
    }

    func moveSelectionEnd(to point: CGPoint) async {
        guard let first = selectedRects.first else { return }
        let fixed = dragFixed ?? CGPoint(x: first.minX + 1, y: first.midY)
        dragFixed = fixed
        await select(from: fixed, to: point)
    }

    func handleReleased() {
        dragFixed = nil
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
        let anchor = anchors.anchor(quoting: picked.text, before: picked.before, after: picked.after, on: pageText)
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
        highlights.select(ReadingSelection(source: selectionSource, anchor: selectedAnchor, frame: frame, gapAbove: 8, gapBelow: 8))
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
        landed = nil
        scrolled = nil
        switch landing {
        case .first:
            regionIndex = 0
        case .last:
            regionIndex = max(regions.count - 1, 0)
        case .anchor(let anchor):
            regionIndex = text.map { regionIndex(for: anchor, in: $0) } ?? 0
            focus = text.flatMap { focus(for: anchor, in: $0) }
            landed = anchor
            landOnPendingFocus()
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
        if let exact = text.blocks.first(where: { $0.kind != .other && anchors.matches(anchor, text: $0.text) }) {
            return exact
        }
        if let index = anchors.blockIndex(of: anchor, in: text) {
            return TextAnchorService.readable(text)[index]
        }
        return text.blocks.first { $0.kind == .other && anchors.matches(anchor, text: $0.text) }
    }

    private func focus(for anchor: TextAnchor?, in text: PageText) -> CGRect? {
        guard let anchor, let block = block(for: anchor, in: text) else { return nil }
        let count = max(block.text.count, 1)
        let offset = anchors.offset(of: anchor, in: block.text) ?? 0
        let lines = max((block.bounds.height / Self.lineEstimate).rounded(), 1)
        let line = (CGFloat(offset) / CGFloat(count) * lines).rounded(.down)
        let depth = min(line / lines, 1) * block.bounds.height
        return CGRect(x: block.bounds.minX, y: block.bounds.minY, width: block.bounds.width, height: block.bounds.height - depth)
    }

    static let lineEstimate: CGFloat = 12

    private func landOnPendingFocus() {
        guard let rect = highlights.takeFocus(page: pageIndex) else { return }
        let best = regions.indices.max { first, second in
            Self.shared(regions[first].bounds, rect) < Self.shared(regions[second].bounds, rect)
        }
        regionIndex = best ?? 0
        focus = rect
        landed = nil
    }

    private static func shared(_ region: CGRect, _ rect: CGRect) -> CGFloat {
        let common = region.intersection(rect)
        return common.isNull ? 0 : common.width * common.height
    }

    func scrolled(toTop pageY: CGFloat, moved: CGFloat, screen: CGFloat) {
        guard let region, let pageText else { return }
        if abs(moved) > screen {
            highlights.onLeftLanding()
        }
        let blocks = TextAnchorService.readable(pageText).filter { $0.order >= region.firstOrder && $0.order <= region.lastOrder }
        guard let block = blocks.first(where: { $0.bounds.minY < pageY - 4 }) else { return }
        landed = nil
        let lines = max((block.bounds.height / Self.lineEstimate).rounded(), 1)
        let line = max(((block.bounds.maxY - pageY) / max(block.bounds.height, 1) * lines).rounded(), 0)
        let offset = Int(CGFloat(block.text.count) * min(line / lines, 1))
        scrolled = anchors.anchor(at: offset, in: block.text, pageIndex: pageIndex)
        reportPosition()
    }

    private func regionIndex(for anchor: TextAnchor?, in text: PageText) -> Int {
        guard let block = block(for: anchor, in: text) else { return 0 }
        return regions.firstIndex { block.order >= $0.firstOrder && block.order <= $0.lastOrder } ?? 0
    }

    private func reportPosition() {
        guard let region else { return }
        let inside = (pageText?.blocks ?? []).filter { $0.order >= region.firstOrder && $0.order <= region.lastOrder && !$0.text.isEmpty }.sorted { $0.order < $1.order }
        let block = inside.first { $0.kind != .other } ?? inside.first
        let anchor = scrolled ?? landed ?? block.map { anchors.anchor(forStartOf: $0.text, pageIndex: pageIndex) }
        events.onPositionChange(ReadingPosition(pageIndex: pageIndex, anchor: anchor, mode: .column))
    }
}
