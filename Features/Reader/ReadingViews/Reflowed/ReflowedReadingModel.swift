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
    var character: Int?
}

private let floatingKinds: Set<BlockKind> = [.caption, .table, .figure, .footnote]

@MainActor
final class ReflowedLandingBudget {
    private var token = 0
    private var remaining = 0
    private var top: CGFloat?

    private func follow(_ jump: ReflowedJump) {
        guard jump.token != token else { return }
        token = jump.token
        remaining = 3
        top = nil
    }

    func finish(for jump: ReflowedJump) {
        follow(jump)
        remaining = 0
    }

    func spend(for jump: ReflowedJump) -> Bool {
        follow(jump)
        guard remaining > 0 else { return false }
        remaining -= 1
        return true
    }

    func seen(_ top: CGFloat, for jump: ReflowedJump) {
        follow(jump)
        self.top = top
    }

    func isSettled(_ jump: ReflowedJump, at line: CGFloat) -> Bool {
        follow(jump)
        return top.map { abs($0 - line) < 1 } ?? false
    }
}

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
    @ObservationIgnored private let links = ReferenceLinkAdapter()
    @ObservationIgnored private let anchors: TextAnchorService
    @ObservationIgnored let budget = ReflowedLandingBudget()
    @ObservationIgnored private var placed: [String: [ReflowedMark]] = [:]
    @ObservationIgnored private var placedMarks: [HighlightSnapshot]?
    @ObservationIgnored private var placedItems: [Int: [ReflowedItem]] = [:]
    @ObservationIgnored private var loading: Set<Int> = []
    @ObservationIgnored private var pinned: ReadingPosition?
    @ObservationIgnored private var pinnedRegion: CGRect?
    @ObservationIgnored private let textViews = NSMapTable<NSString, ReflowedMarkTextView>.strongToWeakObjects()
    @ObservationIgnored private var landing: CGFloat?
    @ObservationIgnored private var landings = 0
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
        anchors: TextAnchorService = TextAnchorService(),
        cropLimit: Int = 4
    ) {
        self.anchors = anchors
        self.appearance = appearance
        self.highlights = highlights
        self.cropLimit = cropLimit
        self.paper = paper
        self.extractor = extractor
        self.renderer = renderer
        self.events = events
    }

    var face: ReadingFace {
        appearance.face
    }

    func selectableText(of item: ReflowedItem) -> String? {
        guard !item.isPage else { return nil }
        switch item.kind {
        case .paragraph, .caption, .footnote: return item.text
        case .figure, .table: return item.caption
        case .heading, .equation, .other: return nil
        }
    }

    var textScale: CGFloat {
        appearance.textScale
    }

    func openCrop(_ item: ReflowedItem) {
        highlights.mediator.send(.cropTapped(ReadingCrop(kind: item.kind, pageIndex: item.pageIndex, bounds: item.bounds, caption: item.caption, text: item.text)))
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
        let paragraphs = loaded.keys.sorted().flatMap { loaded[$0] ?? [] }
        for mark in marks {
            var loose: (id: String, mark: ReflowedMark, score: Int)?
            var exact: (id: String, mark: ReflowedMark)?
            for item in paragraphs where item.pageIndex == mark.anchor.pageIndex || item.breaks.contains(where: { $0.pageIndex == mark.anchor.pageIndex }) {
                guard let text = selectableText(of: item), let found = anchors.find(mark.anchor, in: text) else { continue }
                let drawn = ReflowedMark(id: mark.id, range: NSRange(found.range, in: text), color: mark.color, note: mark.note)
                if found.exact {
                    exact = (item.id, drawn)
                    break
                }
                if found.score > (loose?.score ?? -1) { loose = (item.id, drawn, found.score) }
            }
            if exact == nil {
                let page = mark.anchor.pageIndex
                let near = paragraphs.filter { !$0.isPage && ($0.pageIndex == page || $0.pageIndex == page + 1 || $0.breaks.contains { $0.pageIndex == page }) }
                let spread = spanning(mark, over: near)
                if spread.count > 1 {
                    for (id, drawn) in spread { result[id, default: []].append(drawn) }
                    continue
                }
            }
            if let shown = exact ?? loose.map({ (id: $0.id, mark: $0.mark) }) {
                result[shown.id, default: []].append(shown.mark)
            } else {
                let page = mark.anchor.pageIndex
                let near = paragraphs.filter { !$0.isPage && ($0.pageIndex == page || $0.breaks.contains { $0.pageIndex == page }) }
                for (id, drawn) in pieces(of: mark, in: near) { result[id, default: []].append(drawn) }
            }
        }
        return result
    }

    private func pieces(of mark: HighlightSnapshot, in near: [ReflowedItem]) -> [(String, ReflowedMark)] {
        let words = mark.anchor.quoted.split(whereSeparator: \.isWhitespace)
        let texts = near.compactMap { item in selectableText(of: item).map { (item.id, $0) } }
        guard words.count >= 6, words.count <= 400, !texts.isEmpty else { return [] }
        let locate = { (from: Int, count: Int) -> (String, ReflowedMark)? in
            let probe = TextAnchor(quoted: words[from..<(from + count)].joined(separator: " "), before: "", after: "", pageIndex: mark.anchor.pageIndex)
            for (id, text) in texts {
                if let found = self.anchors.range(of: probe, in: text) {
                    return (id, ReflowedMark(id: mark.id, range: NSRange(found, in: text), color: mark.color))
                }
            }
            return nil
        }
        var drawn: [(String, ReflowedMark)] = []
        var start = 0
        while words.count - start >= 3 {
            guard locate(start, 3) != nil else {
                start += 1
                continue
            }
            var low = 3
            var high = words.count - start
            while low < high {
                let middle = (low + high + 1) / 2
                if locate(start, middle) != nil { low = middle } else { high = middle - 1 }
            }
            if let piece = locate(start, low) { drawn.append(piece) }
            start += low
        }
        return drawn
    }

    private func spanning(_ mark: HighlightSnapshot, over near: [ReflowedItem]) -> [(String, ReflowedMark)] {
        var joined = ""
        var count = 0
        var spans: [(item: ReflowedItem, start: Int, length: Int)] = []
        for item in near {
            let text = selectableText(of: item) ?? (item.kind == .heading || item.kind == .other ? item.text : "")
            guard !text.isEmpty else { continue }
            if joined.hasSuffix("-") {
                joined.removeLast()
                count -= 1
            } else if !joined.isEmpty {
                joined += " "
                count += 1
            }
            spans.append((item, count, text.count))
            joined += text
            count += text.count
        }
        guard let found = anchors.find(mark.anchor, in: joined) else { return [] }
        let lower = joined.distance(from: joined.startIndex, to: found.range.lowerBound)
        let upper = joined.distance(from: joined.startIndex, to: found.range.upperBound)
        var drawn: [(String, ReflowedMark)] = []
        for span in spans {
            let from = max(lower, span.start) - span.start
            let to = min(upper, span.start + span.length) - span.start
            guard from < to, let text = selectableText(of: span.item) else { continue }
            let start = text.index(text.startIndex, offsetBy: from)
            let end = text.index(text.startIndex, offsetBy: to)
            drawn.append((span.item.id, ReflowedMark(id: mark.id, range: NSRange(start..<end, in: text), color: mark.color)))
        }
        return drawn
    }

    func select(_ range: NSRange?, frame: CGRect, in item: ReflowedItem) {
        guard let text = selectableText(of: item), let range, let selected = Range(range, in: text), !selected.isEmpty else {
            highlights.deselect(source: item.id)
            return
        }
        let offset = text.distance(from: text.startIndex, to: selected.lowerBound)
        let page = item.breaks.last { $0.offset <= offset }?.pageIndex ?? item.pageIndex
        let anchor = anchors.anchor(in: text, selected: selected, pageIndex: page)
        let selection = ReadingSelection(source: item.id, anchor: anchor, frame: frame)
        guard highlights.selection != selection else { return }
        highlights.select(selection)
    }

    func open(_ url: URL) -> Bool {
        guard case .mentionTapped(let mention) = links.event(for: url) else { return false }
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

    func attach(_ view: ReflowedMarkTextView, to id: String) {
        view.itemID = id
        textViews.setObject(view, forKey: id as NSString)
    }

    private func textView(_ id: String) -> ReflowedMarkTextView? {
        guard let view = textViews.object(forKey: id as NSString), view.itemID == id else { return nil }
        return view
    }

    private var travel: (offset: CGFloat, screen: CGFloat)? {
        for case let view as ReflowedMarkTextView in textViews.objectEnumerator() ?? NSEnumerator() {
            if let travel = view.travel { return travel }
        }
        return nil
    }

    func land(_ jump: ReflowedJump) -> Bool {
        guard let character = jump.character else { return true }
        return textView(jump.id)?.scrollEnclosing(to: character) ?? false
    }

    func userScrolled() {
        if pinned != nil || landings != highlights.landings {
            landings = highlights.landings
            landing = travel?.offset
        }
        pinned = nil
        jump = nil
    }

    func scrollPhaseChanged(isMoving: Bool) {
        if isMoving {
            highlights.scrollBegan()
        } else {
            highlights.scrollEnded()
            guard pinned == nil else { return }
            reportPosition()
            if let landing, let travel, abs(travel.offset - landing) > travel.screen {
                self.landing = nil
                highlights.mediator.send(.leftLanding)
            }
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
        pinnedRegion = highlights.takeFocus(page: page)
        assertPin()
        if items[page] == nil {
            Task { await load(page: page) }
        }
    }

    private func assertPin() {
        guard let pinned else { return }
        let id = itemID(for: pinned) ?? Self.placeholderID(pinned.pageIndex)
        jump = ReflowedJump(id: id, token: (jump?.token ?? 0) + 1, character: character(of: pinned, in: id))
        guard id != topID else { return }
        topID = id
        reportPosition()
    }

    func reportPosition() {
        guard let position = currentPosition() else { return }
        events.onPositionChange(position)
    }

    private func item(_ id: String) -> ReflowedItem? {
        for pageItems in items.values {
            if let found = pageItems.first(where: { $0.id == id }) { return found }
        }
        return nil
    }

    private func character(of position: ReadingPosition, in id: String) -> Int? {
        guard let anchor = position.anchor, let item = item(id), item.kind == .paragraph, !item.isPage else { return nil }
        guard let range = anchors.range(of: anchor, in: item.text) else { return nil }
        let offset = range.lowerBound.utf16Offset(in: item.text)
        return offset > 0 ? offset : nil
    }

    private func currentPosition() -> ReadingPosition? {
        guard let topID else { return nil }
        if let pinned, pinned.anchor != nil, itemID(for: pinned) == topID { return pinned }
        guard let item = item(topID) else { return nil }
        guard !item.isPage else { return ReadingPosition(pageIndex: item.pageIndex, anchor: nil, mode: .reflowed) }
        if item.pageIndex == 0, pinned?.anchor == nil, (travel?.offset ?? 0) <= 1 { return ReadingPosition(pageIndex: 0, anchor: nil, mode: .reflowed) }
        let top = item.kind == .paragraph ? textView(topID)?.topCharacter() ?? 0 : 0
        guard top > 0, top < item.text.utf16.count else {
            return ReadingPosition(pageIndex: item.pageIndex, anchor: anchors.anchor(forStartOf: item.text, pageIndex: item.pageIndex), mode: .reflowed)
        }
        let offset = item.text.distance(from: item.text.startIndex, to: String.Index(utf16Offset: top, in: item.text))
        let page = item.breaks.last { $0.offset <= offset }?.pageIndex ?? item.pageIndex
        return ReadingPosition(pageIndex: page, anchor: anchors.anchor(at: offset, in: item.text, pageIndex: page), mode: .reflowed)
    }

    private func itemID(for position: ReadingPosition) -> String? {
        let page = position.pageIndex
        let carried = (items[page - 1] ?? []).filter { $0.breaks.contains { $0.pageIndex == page } }
        guard let pageItems = items[page] else {
            return position.anchor.flatMap { anchor in carried.first { anchors.matches(anchor, text: $0.text) }?.id }
        }
        if position == pinned, let region = pinnedRegion, let match = pageItems.first(where: { ($0.kind == .figure || $0.kind == .table) && $0.bounds.intersects(region) }) {
            return match.id
        }
        if let anchor = position.anchor, let match = (pageItems + carried).first(where: { anchors.matches(anchor, text: $0.text) }) {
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
