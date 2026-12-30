// Observable state of the reflowed view: loaded page items, scroll target and position reporting.
import CoreGraphics
import Foundation
import Observation
import OSLog
import SwiftUI

struct ReflowedItem: Identifiable, Equatable, Sendable {
    let id: String
    var pageIndex: Int
    var kind: BlockKind
    var text: String
    var caption: String?
    var markers: [String] = []
    var continuation: [PageRect] = []
    var blocks: [TextBlock]
    var isPage = false
    var scripts: [ScriptRun] = []
    var breaks: [ReflowedBreak] = []

    var bounds: CGRect {
        blocks.reduce(CGRect.null) { $0.union($1.bounds) }
    }
}

struct ReflowedBreak: Equatable, Sendable {
    var offset: Int
    var pageIndex: Int
}

struct ReflowedJump: Equatable, Sendable {
    var id: String
    var token: Int
}

private let floatingKinds: Set<BlockKind> = [.caption, .table, .figure, .footnote]

@MainActor
@Observable
final class ReflowedReadingModel {
    let paper: PaperHandle
    private(set) var topID: String?
    private(set) var jump: ReflowedJump?
    let appearance: ReadingAppearance
    let highlights: ReadingHighlights
    private(set) var items: [Int: [ReflowedItem]] = [:]
    private(set) var crops: [String: CGImage] = [:]
    private(set) var unshown: Set<String> = []

    @ObservationIgnored private let extractor: any TextExtracting
    @ObservationIgnored private let renderer: PageImageRenderer
    @ObservationIgnored private let events: ReadingEvents
    @ObservationIgnored private let detector = ReferenceMentionDetector()
    @ObservationIgnored private let anchors = TextAnchorService()
    @ObservationIgnored private var placed: [String: [ReflowedMark]] = [:]
    @ObservationIgnored private var placedMarks: [HighlightSnapshot]?
    @ObservationIgnored private var placedItems: [Int: [ReflowedItem]] = [:]
    @ObservationIgnored private var loading: Set<Int> = []
    @ObservationIgnored private var pinned: ReadingPosition?
    @ObservationIgnored private var stitched: Set<[Int]> = []
    @ObservationIgnored private var visibleCrops: Set<String> = []
    @ObservationIgnored private var cropOrder: [String] = []
    @ObservationIgnored private let cropLimit: Int
    @ObservationIgnored private let logger = Logger(subsystem: "com.carstensingh.margin", category: "reader")

    init(
        paper: PaperHandle,
        extractor: any TextExtracting,
        renderer: PageImageRenderer,
        events: ReadingEvents,
        appearance: ReadingAppearance = ReadingAppearance(),
        highlights: ReadingHighlights = ReadingHighlights(),
        cropLimit: Int = 4
    ) {
        self.appearance = appearance
        self.highlights = highlights
        self.cropLimit = cropLimit
        self.paper = paper
        self.extractor = extractor
        self.renderer = renderer
        self.events = events
    }

    var textScale: CGFloat {
        appearance.textScale
    }

    func requestColumnView(of item: ReflowedItem) {
        events.onModeRequest(ReadingPosition(pageIndex: item.pageIndex, anchor: nil, mode: .column))
    }

    static func placeholderID(_ page: Int) -> String {
        "page-\(page)"
    }

    func links(for item: ReflowedItem) -> [(range: Range<String.Index>, url: URL)] {
        detector.links(in: item.text, pageIndex: item.pageIndex)
    }

    func marks(for item: ReflowedItem) -> [ReflowedMark] {
        let marks = highlights.marks
        let loaded = items
        if placedMarks != marks || placedItems != loaded {
            placedMarks = marks
            placedItems = loaded
            placed = place(marks, in: loaded)
        }
        return placed[item.id] ?? []
    }

    private func place(_ marks: [HighlightSnapshot], in loaded: [Int: [ReflowedItem]]) -> [String: [ReflowedMark]] {
        var result: [String: [ReflowedMark]] = [:]
        let paragraphs = loaded.keys.sorted().flatMap { loaded[$0] ?? [] }.filter { $0.kind == .paragraph && !$0.isPage }
        for mark in marks {
            var loose: (id: String, mark: ReflowedMark)?
            var exact: (id: String, mark: ReflowedMark)?
            for item in paragraphs where item.pageIndex == mark.anchor.pageIndex || item.breaks.contains(where: { $0.pageIndex == mark.anchor.pageIndex }) {
                guard let found = anchors.find(mark.anchor, in: item.text) else { continue }
                let drawn = ReflowedMark(id: mark.id, range: NSRange(found.range, in: item.text), color: mark.color)
                if found.exact {
                    exact = (item.id, drawn)
                    break
                }
                if loose == nil { loose = (item.id, drawn) }
            }
            if let shown = exact ?? loose {
                result[shown.id, default: []].append(shown.mark)
            }
        }
        return result
    }

    func select(_ range: NSRange?, frame: CGRect, in item: ReflowedItem) {
        guard let range, let selected = Range(range, in: item.text), !selected.isEmpty else {
            highlights.deselect(source: item.id)
            return
        }
        let offset = item.text.distance(from: item.text.startIndex, to: selected.lowerBound)
        let page = item.breaks.last { $0.offset <= offset }?.pageIndex ?? item.pageIndex
        let anchor = anchors.anchor(in: item.text, selected: selected, pageIndex: page)
        let selection = ReadingSelection(source: item.id, anchor: anchor, frame: frame)
        guard highlights.selection != selection else { return }
        highlights.select(selection)
        events.onSelection(anchor)
    }

    func open(_ url: URL) -> Bool {
        guard let mention = detector.mention(from: url) else { return false }
        events.onReferenceMention(mention)
        return true
    }

    func load(page: Int) async {
        guard items[page] == nil, !loading.contains(page) else { return }
        loading.insert(page)
        defer { loading.remove(page) }
        do {
            let extractor = extractor
            let document = DocumentHandle(paperID: paper.id, fileURL: paper.fileURL)
            let text = try await Task { try await extractor.extract(page: page, of: document) }.value
            items[page] = makeItems(from: text)
        } catch {
            logger.error("Reflowed text for page \(page) unavailable: \(error)")
            let size = await renderer.pageSize(page, of: paper.fileURL)
            let item = pageItem(page, size: size ?? ReadingStyle.fallbackPageSize)
            if size == nil {
                unshown.insert(item.id)
            }
            items[page] = [item]
        }
        stitch(page - 1)
        stitch(page)
        assertPin()
    }

    var isPinned: Bool {
        pinned != nil
    }

    func userScrolled() {
        pinned = nil
        jump = nil
    }

    func scrollPhaseChanged(isMoving: Bool) {
        if isMoving {
            highlights.scrollBegan()
        } else {
            highlights.scrollEnded()
        }
    }

    func visibleItemChanged(_ id: String?) {
        guard pinned == nil, let id, id != topID else { return }
        topID = id
        reportPosition()
    }

    func cropAppeared(_ item: ReflowedItem) async {
        visibleCrops.insert(item.id)
        cropOrder.removeAll { $0 == item.id }
        cropOrder.append(item.id)
        if crops[item.id] == nil {
            let region = item.isPage ? item.bounds : item.bounds.insetBy(dx: -2, dy: -2)
            let fitted = 3 * ReadingStyle.columnWidth / max(region.width, 1)
            let density: CGFloat = if item.isPage { min(3, max(1, fitted)) } else { switch item.kind {
            case .table: region.width > ReadingStyle.columnWidth ? 3 : max(4, fitted)
            case .figure: min(4, max(2, fitted))
            default: region.width > ReadingStyle.columnWidth ? 3 : 4
            } }
            let image = await renderer.image(page: item.pageIndex, of: paper.fileURL, region: region, background: .paper, pixelsPerPoint: density, maxPixels: 2400)
            if let image {
                crops[item.id] = image
            } else if item.isPage {
                unshown.insert(item.id)
            }
        }
        trimCrops()
    }

    func cropDisappeared(_ id: String) {
        visibleCrops.remove(id)
        trimCrops()
    }

    private func trimCrops() {
        let hidden = cropOrder.filter { !visibleCrops.contains($0) && crops[$0] != nil }
        for id in hidden.dropLast(cropLimit) {
            crops[id] = nil
        }
        cropOrder.removeAll { crops[$0] == nil && !visibleCrops.contains($0) }
    }

    func scroll(to position: ReadingPosition) {
        let page = min(max(position.pageIndex, 0), max(paper.pageCount - 1, 0))
        pinned = ReadingPosition(pageIndex: page, anchor: position.anchor, mode: .reflowed)
        assertPin()
        if items[page] == nil {
            Task { await load(page: page) }
        }
    }

    private func assertPin() {
        guard let pinned else { return }
        let id = itemID(for: pinned) ?? Self.placeholderID(pinned.pageIndex)
        jump = ReflowedJump(id: id, token: (jump?.token ?? 0) + 1)
        guard id != topID else { return }
        topID = id
        reportPosition()
    }

    func reportPosition() {
        guard let position = currentPosition() else { return }
        events.onPositionChange(position)
    }

    func position(from region: VisibleRegion) -> ReadingPosition {
        let visible = items[region.pageIndex]?.first { !$0.isPage && $0.bounds.intersects(region.rect) }
        let anchor = visible.map { anchors.anchor(forStartOf: $0.text, pageIndex: region.pageIndex) }
        return ReadingPosition(pageIndex: region.pageIndex, anchor: anchor, mode: .reflowed)
    }

    func highlightRects(for anchor: TextAnchor) -> [PageRect] {
        (items[anchor.pageIndex] ?? [])
            .filter { !$0.isPage && anchors.matches(anchor, text: $0.text) }
            .flatMap { item in item.blocks.map { PageRect(pageIndex: item.pageIndex, rect: $0.bounds) } + item.continuation }
    }

    private func currentPosition() -> ReadingPosition? {
        guard let topID else { return nil }
        for (page, pageItems) in items {
            if let item = pageItems.first(where: { $0.id == topID }) {
                let anchor = item.isPage ? nil : anchors.anchor(forStartOf: item.text, pageIndex: page)
                return ReadingPosition(pageIndex: page, anchor: anchor, mode: .reflowed)
            }
        }
        return nil
    }

    private func itemID(for position: ReadingPosition) -> String? {
        guard let pageItems = items[position.pageIndex] else { return nil }
        if let anchor = position.anchor, let match = pageItems.first(where: { anchors.matches(anchor, text: $0.text) }) {
            return match.id
        }
        return pageItems.first?.id
    }

    private func makeItems(from page: PageText) -> [ReflowedItem] {
        var result: [ReflowedItem] = []
        for block in page.blocks.sorted(by: { $0.order < $1.order }) where block.kind != .other {
            if block.kind == .paragraph, let open = openParagraph(in: result), continues(result[open].text, into: block.text) {
                result[open].scripts = joined(result[open].scripts, of: result[open].text, block.scripts)
                result[open].text = joined(result[open].text, block.text)
                result[open].blocks.append(block)
            } else if block.kind == .caption, let last = result.last, last.kind == .figure, last.caption == nil, CaptionLabel.kind(of: block.text) == .figure {
                result[result.count - 1].caption = block.text
                result[result.count - 1].text = block.text
                result[result.count - 1].scripts = block.scripts
            } else if block.kind == .figure, let last = result.last, last.kind == .caption, CaptionLabel.kind(of: last.text) == .figure {
                var figure = last
                figure.kind = .figure
                figure.caption = last.text
                figure.blocks = [block]
                result[result.count - 1] = figure
            } else if block.kind == .table, let last = result.last, last.kind == .caption, CaptionLabel.kind(of: last.text) == .table {
                var table = last
                table.kind = .table
                table.caption = last.text
                table.text = block.text
                table.blocks = [block]
                result[result.count - 1] = table
            } else {
                let id = "page-\(page.pageIndex)-block-\(block.order)"
                result.append(ReflowedItem(id: id, pageIndex: page.pageIndex, kind: block.kind, text: block.text, blocks: [block], scripts: block.scripts))
            }
        }
        return placeFootnotes(result)
    }

    private func openParagraph(in items: [ReflowedItem]) -> Int? {
        guard let index = items.lastIndex(where: { !floatingKinds.contains($0.kind) }), items[index].kind == .paragraph else { return nil }
        return index
    }

    private func joined(_ first: String, _ second: String) -> String {
        first.hasSuffix("-") ? first.dropLast() + second : first + " " + second
    }

    private func joined(_ first: [ScriptRun], of text: String, _ second: [ScriptRun]) -> [ScriptRun] {
        let length = text.count
        let kept = text.hasSuffix("-") ? length - 1 : length
        let shift = text.hasSuffix("-") ? kept : length + 1
        let head = first.compactMap { run -> ScriptRun? in
            let upper = min(run.range.upperBound, kept)
            return run.range.lowerBound < upper ? ScriptRun(range: run.range.lowerBound..<upper, kind: run.kind) : nil
        }
        return head + second.map { ScriptRun(range: ($0.range.lowerBound + shift)..<($0.range.upperBound + shift), kind: $0.kind) }
    }

    private func pageItem(_ page: Int, size: CGSize) -> ReflowedItem {
        let block = TextBlock(text: "", kind: .figure, bounds: CGRect(origin: .zero, size: size), order: 0)
        return ReflowedItem(id: "page-\(page)-whole", pageIndex: page, kind: .figure, text: "Page \(page + 1)", blocks: [block], isPage: true)
    }

    private func isFallback(_ page: Int) -> Bool {
        items[page]?.contains(where: \.isPage) ?? false
    }

    private func hasProse(_ page: Int) -> Bool {
        items[page]?.contains { !floatingKinds.contains($0.kind) } ?? false
    }

    private func stitch(_ page: Int) {
        var tailPage = page
        while tailPage > 0, items[tailPage] != nil, !hasProse(tailPage), !isFallback(tailPage) { tailPage -= 1 }
        var headPage = page + 1
        while headPage < paper.pageCount - 1, items[headPage] != nil, !hasProse(headPage), !isFallback(headPage) { headPage += 1 }
        guard tailPage >= 0, tailPage < headPage, var before = items[tailPage], var after = items[headPage] else { return }
        guard stitched.insert([tailPage, headPage]).inserted else { return }
        guard
            let tail = openParagraph(in: before),
            let head = after.firstIndex(where: { !floatingKinds.contains($0.kind) }),
            after[head].kind == .paragraph,
            continues(before[tail].text, into: after[head].text)
        else { return }
        let moved = after.remove(at: head)
        before[tail].scripts = joined(before[tail].scripts, of: before[tail].text, moved.scripts)
        let length = before[tail].text.count
        let start = before[tail].text.hasSuffix("-") ? length - 1 : length + 1
        before[tail].breaks += [ReflowedBreak(offset: start, pageIndex: moved.pageIndex)] + moved.breaks.map { ReflowedBreak(offset: $0.offset + start, pageIndex: $0.pageIndex) }
        before[tail].text = joined(before[tail].text, moved.text)
        before[tail].markers += moved.markers
        before[tail].continuation += moved.blocks.map { PageRect(pageIndex: moved.pageIndex, rect: $0.bounds) } + moved.continuation
        items[tailPage] = before
        items[headPage] = after
    }

    func footnoteMarker(of text: String) -> Range<String.Index>? {
        text.firstMatch(of: #/^(\d{1,2}|[*†‡§¶])/#)?.range
    }

    func citation(of marker: String, in text: String) -> Range<String.Index>? {
        for form in [marker, ScriptText.unicodeForm(marker, as: .raised)].compactMap({ $0 }) {
            var start = text.startIndex
            while let range = text.range(of: form, range: start..<text.endIndex) {
                let cited = text[..<range.lowerBound].firstMatch(of: #/(\p{Ll}{3,}|[.,;:)\u{201D}"\u{2019}])$/#) != nil
                let ends = range.upperBound == text.endIndex || !text[range.upperBound].isNumber
                if cited, ends { return range }
                start = range.upperBound
            }
        }
        return nil
    }

    private func placeFootnotes(_ items: [ReflowedItem]) -> [ReflowedItem] {
        var result = items.filter { $0.kind != .footnote }
        for note in items where note.kind == .footnote {
            let marker = footnoteMarker(of: note.text).map { String(note.text[$0]) }
            let citing = marker.flatMap { marker in
                result.firstIndex { $0.kind == .paragraph && citation(of: marker, in: $0.text) != nil }
            }
            if let marker, let citing {
                result[citing].markers.append(marker)
                var next = citing + 1
                while next < result.count, result[next].kind == .footnote { next += 1 }
                result.insert(note, at: next)
            } else if let original = items.firstIndex(of: note), let after = items[..<original].last(where: { $0.kind != .footnote }), let anchor = result.firstIndex(where: { $0.id == after.id }) {
                var next = anchor + 1
                while next < result.count, result[next].kind == .footnote { next += 1 }
                result.insert(note, at: next)
            } else {
                result.insert(note, at: 0)
            }
        }
        return result
    }

    private func continues(_ first: String, into second: String) -> Bool {
        guard let end = first.last(where: { !$0.isWhitespace }), let start = second.first(where: { !$0.isWhitespace }) else { return false }
        guard !".?!:\u{201D}\")".contains(end) else { return false }
        return start.isLowercase || (start.isNumber && second.prefixMatch(of: #/\s*\d+[.)\]]/#) == nil)
    }
}
