// Checks on fixtures that highlights made in one reading view show in the other and survive re-extraction.
import CoreGraphics
import Foundation
import PDFKit
import Testing
@testable import ReaderLab

@MainActor
struct HighlightFixtureTests {
    private let service = TextAnchorService()
    private let silent = ReadingEvents(onSelection: { _ in }, onReferenceMention: { _ in }, onPositionChange: { _ in })

    private func settle(_ model: ColumnReadingModel) async throws {
        for _ in 0..<2000 where model.stepCount < 1 {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(model.stepCount >= 1)
    }

    private func snapshot(_ anchor: TextAnchor, paper: PaperID, color: HighlightColor = .yellow) -> HighlightSnapshot {
        HighlightSnapshot(id: HighlightID(), paperID: paper, anchor: anchor, section: nil, color: color, note: nil, dateCreated: .now, dateModified: .now)
    }

    nonisolated static let pages: [(String, Int, Int)] = [
        ("01-two-column-ecology", 14, 6),
        ("02-two-column-physics", 9, 4),
        ("03-two-column-social-science", 17, 5),
        ("04-single-column-math", 19, 9),
        ("05-scanned-medicine", 5, 1)
    ]

    @Test(arguments: pages)
    func aHighlightMadeInReflowedViewShowsInColumnViewAndSurvivesReExtraction(name: String, pageCount: Int, page: Int) async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: Fixture.url(name), pageCount: pageCount)
        let shared = ReadingHighlights()
        let reflowed = ReflowedReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        await reflowed.load(page: page)
        let prose = (reflowed.items[page] ?? []).filter { $0.kind == .paragraph && $0.breaks.isEmpty && $0.text.split(separator: " ").count >= 30 }
        let item = try #require(prose.isEmpty ? nil : prose[prose.count / 2], "No paragraph on \(name) page \(page)")
        let words = item.text.split(separator: " ")
        let quote = words[8..<20].joined(separator: " ")
        let selected = try #require(item.text.range(of: quote))
        reflowed.select(NSRange(selected, in: item.text), frame: CGRect(x: 28, y: 300, width: 346, height: 56), in: item)
        let anchor = try #require(shared.selection?.anchor)
        #expect(anchor.quoted == quote)
        #expect(anchor.pageIndex == page)
        shared.marks = [snapshot(anchor, paper: paper.id)]
        shared.clearSelection()

        let drawn = try #require(reflowed.marks(for: item).first)
        #expect(drawn.range == NSRange(selected, in: item.text))

        let column = ColumnReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        column.show(ReadingPosition(pageIndex: page, anchor: anchor, mode: .column))
        try await settle(column)
        await column.refreshMarks()
        let mark = try #require(column.marks.first, "Column view lost the highlight on \(name) page \(page)")
        let area = item.bounds.insetBy(dx: -6, dy: -6)
        #expect(mark.rects.allSatisfy { area.intersects($0) }, "Column rects left the paragraph on \(name) page \(page)")

        let fresh = try await TextExtractionChain.make().extract(page: page, of: DocumentHandle(paperID: paper.id, fileURL: paper.fileURL))
        let rebuilt = rewrapped(fresh)
        #expect(rebuilt.blocks.map(\.text) != TextAnchorService.readable(fresh).map(\.text))
        guard case .exact(let range) = service.resolve(anchor, in: rebuilt) else {
            Issue.record("Anchor did not resolve exactly in a differently wrapped extraction on \(name) page \(page)")
            return
        }
        let hay = service.normalize(rebuilt.blocks.map(\.text).joined(separator: "\n"))
        #expect(String(Array(hay)[range]) == service.normalize(quote))

        if let raw = PDFDocument(url: paper.fileURL)?.page(at: page)?.string, raw.split(separator: " ").count > 50 {
            let exact = await PageImageRenderer().rects(of: anchor, page: page, of: paper.fileURL)
            #expect(!exact.isEmpty, "No exact rects from the plain PDFKit text on \(name) page \(page): \(quote)")
            #expect(exact.allSatisfy { area.intersects($0) }, "Exact rects left the paragraph on \(name) page \(page)")
        }
    }

    private func rewrapped(_ page: PageText) -> PageText {
        let words = TextAnchorService.flowed(page).split(separator: " ").map(String.init)
        var blocks: [TextBlock] = []
        var lines: [String] = []
        var line: [String] = []
        for (index, word) in words.enumerated() {
            let breaks = line.count == 6
            if breaks, word.count >= 8, word.allSatisfy(\.isLetter) {
                let cut = word.index(word.startIndex, offsetBy: word.count / 2)
                line.append(String(word[..<cut]) + "-")
                lines.append(line.joined(separator: " "))
                line = [String(word[cut...])]
            } else {
                line.append(word.replacingOccurrences(of: "fi", with: "\u{FB01}"))
                if breaks {
                    lines.append(line.joined(separator: "  "))
                    line = []
                }
            }
            if lines.count == 9 || index == words.count - 1 {
                if !line.isEmpty, index == words.count - 1 {
                    lines.append(line.joined(separator: " "))
                    line = []
                }
                guard !lines.isEmpty else { continue }
                blocks.append(TextBlock(text: lines.joined(separator: "\n"), kind: .paragraph, bounds: .zero, order: blocks.count))
                lines = []
            }
        }
        return PageText(pageIndex: page.pageIndex, blocks: blocks, source: page.source)
    }

    @Test func aHighlightAcrossAHeadingSkipsTheHeadingInBothViews() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: Fixture.url("01-two-column-ecology"), pageCount: 14)
        let shared = ReadingHighlights()
        let reflowed = ReflowedReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        var found: (page: Int, before: ReflowedItem, heading: ReflowedItem, after: ReflowedItem)?
        for page in 1..<10 where found == nil {
            await reflowed.load(page: page)
            let items = (reflowed.items[page] ?? []).filter { $0.kind == .paragraph || $0.kind == .heading }
            for index in items.indices.dropFirst().dropLast() where items[index].kind == .heading {
                let before = items[index - 1]
                let after = items[index + 1]
                let plain = before.kind == .paragraph && after.kind == .paragraph && before.breaks.isEmpty && after.breaks.isEmpty
                if plain, before.text.split(separator: " ").count >= 12, after.text.split(separator: " ").count >= 12, !before.text.hasSuffix("-") {
                    found = (page, before, items[index], after)
                    break
                }
            }
        }
        let place = try #require(found, "No heading between two paragraphs on fixture 01")
        let lead = place.before.text.split(separator: " ").suffix(6).joined(separator: " ")
        let trail = place.after.text.split(separator: " ").prefix(6).joined(separator: " ")
        let quote = [lead, place.heading.text, trail].joined(separator: " ")
        shared.marks = [snapshot(TextAnchor(quoted: quote, before: "", after: "", pageIndex: place.page), paper: paper.id, color: .sage)]
        let head = try #require(reflowed.marks(for: place.before).first)
        let tail = try #require(reflowed.marks(for: place.after).first)
        #expect(NSMaxRange(head.range) == (place.before.text as NSString).length)
        #expect(tail.range.location == 0)
        #expect(reflowed.marks(for: place.heading).isEmpty)

        let column = ColumnReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        column.show(ReadingPosition(pageIndex: place.page, anchor: nil, mode: .column))
        try await settle(column)
        await column.refreshMarks()
        let rects = try #require(column.marks.first?.rects)
        #expect(rects.contains { place.before.bounds.insetBy(dx: -6, dy: -6).intersects($0) })
        #expect(rects.contains { place.after.bounds.insetBy(dx: -6, dy: -6).intersects($0) })
        #expect(!rects.contains { place.heading.bounds.contains(CGPoint(x: $0.midX, y: $0.midY)) })
    }

    @Test(arguments: pages)
    func aHighlightMadeInColumnViewShowsInReflowedView(name: String, pageCount: Int, page: Int) async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: Fixture.url(name), pageCount: pageCount)
        let shared = ReadingHighlights()
        let column = ColumnReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        column.show(ReadingPosition(pageIndex: page, anchor: nil, mode: .column))
        try await settle(column)
        let text = try #require(column.pageText)
        let prose = TextAnchorService.readable(text).filter { $0.kind == .paragraph && $0.text.split(separator: " ").count >= 30 }
        let block = try #require(prose.isEmpty ? nil : prose[prose.count / 2], "No paragraph on \(name) page \(page)")
        column.layoutChanged(imageFrame: CGRect(x: 0, y: 100, width: column.pageSize.width, height: column.pageSize.height), scale: 1)
        let line = block.bounds.height / 6
        await column.beginSelection(at: CGPoint(x: block.bounds.minX + 20, y: block.bounds.maxY - line))
        await column.extendSelection(to: CGPoint(x: block.bounds.maxX - 20, y: block.bounds.minY + line))
        let selection = try #require(shared.selection, "Nothing selected on \(name) page \(page)")
        #expect(selection.source == column.selectionSource)
        #expect(!column.selectedRects.isEmpty)
        #expect(selection.frame.width > 0)
        let anchor = selection.anchor
        #expect(anchor.quoted.split(separator: " ").count >= 5)
        #expect(!anchor.quoted.contains("\n"))
        shared.marks = [snapshot(anchor, paper: paper.id, color: .sky)]
        shared.clearSelection()
        column.selectionDropped()
        #expect(column.selectedRects.isEmpty)

        let reflowed = ReflowedReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        await reflowed.load(page: page)
        let holders = (reflowed.items[page] ?? []).filter { !reflowed.marks(for: $0).isEmpty }
        let holder = try #require(holders.first, "Reflowed view lost the highlight on \(name) page \(page)")
        let mark = try #require(reflowed.marks(for: holder).first)
        let shownRange = try #require(Range(mark.range, in: holder.text))
        let shown = String(holder.text[shownRange])
        #expect(service.normalize(shown) == service.normalize(anchor.quoted))
        #expect(mark.color == .sky)

        await column.refreshMarks()
        #expect(column.marks.first?.rects.isEmpty == false)
    }

    @Test func captionsAndFootnotesCanBeHighlighted() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: Fixture.url("03-two-column-social-science"), pageCount: 17)
        let shared = ReadingHighlights()
        let reflowed = ReflowedReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        var seen: Set<BlockKind> = []
        for page in 0..<17 {
            await reflowed.load(page: page)
            for item in reflowed.items[page] ?? [] where item.kind != .paragraph && !seen.contains(item.kind) {
                guard let text = reflowed.selectableText(of: item), text.split(separator: " ").count >= 6 else { continue }
                let words = text.split(separator: " ")
                let quote = words[1..<5].joined(separator: " ")
                guard let selected = text.range(of: quote) else { continue }
                reflowed.select(NSRange(selected, in: text), frame: CGRect(x: 28, y: 300, width: 200, height: 23), in: item)
                let anchor = try #require(shared.selection?.anchor)
                #expect(anchor.quoted == quote)
                shared.marks = [snapshot(anchor, paper: paper.id, color: .rose)]
                shared.clearSelection()
                let holders = (reflowed.items.values.flatMap { $0 }).filter { !reflowed.marks(for: $0).isEmpty }
                #expect(holders.count == 1)
                let holder = try #require(holders.first)
                let shown = try #require(reflowed.selectableText(of: holder))
                let mark = try #require(reflowed.marks(for: holder).first)
                let range = try #require(Range(mark.range, in: shown))
                #expect(service.normalize(String(shown[range])) == service.normalize(quote))
                seen.insert(item.kind)
            }
        }
        #expect(seen.contains(.footnote) || seen.contains(.caption))
        #expect(seen.contains(.figure) || seen.contains(.table) || seen.contains(.caption))
        #expect(reflowed.items.values.flatMap { $0 }.filter { $0.kind == .heading }.allSatisfy { reflowed.selectableText(of: $0) == nil })
    }

    @Test func aWordPickedLowerOnThePageIsNotAnchoredToItsFirstOccurrence() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: Fixture.url("01-two-column-ecology"), pageCount: 14)
        let shared = ReadingHighlights()
        let column = ColumnReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        column.show(ReadingPosition(pageIndex: 6, anchor: nil, mode: .column))
        try await settle(column)
        let text = try #require(column.pageText)
        let flowed = TextAnchorService.flowed(text)
        let prose = TextAnchorService.readable(text).filter { $0.kind == .paragraph && $0.text.split(separator: " ").count >= 40 }
        let block = try #require(prose.last)
        let start = try #require(flowed.range(of: String(block.text.prefix(30)))?.lowerBound)
        column.layoutChanged(imageFrame: CGRect(x: 0, y: 100, width: column.pageSize.width, height: column.pageSize.height), scale: 1)
        var checked = 0
        for step in 1...24 {
            let point = CGPoint(x: block.bounds.minX + CGFloat(step) * block.bounds.width / 25, y: block.bounds.minY + block.bounds.height / 2)
            await column.beginSelection(at: point)
            guard let anchor = shared.selection?.anchor, anchor.quoted.count >= 2 else { continue }
            let earlier = flowed[..<start].lowercased().contains(anchor.quoted.lowercased())
            guard earlier else { continue }
            checked += 1
            let found = try #require(service.range(of: anchor, in: flowed))
            #expect(found.lowerBound >= start, "\(anchor.quoted) was anchored to an earlier occurrence")
            shared.marks = [snapshot(anchor, paper: paper.id)]
            await column.refreshMarks()
            let rect = try #require(column.marks.first?.rects.first)
            #expect(block.bounds.insetBy(dx: -4, dy: -4).intersects(rect), "\(anchor.quoted) is drawn outside the paragraph it was picked in")
        }
        #expect(checked >= 3)
    }

    @Test func aHighlightAcrossTwoParagraphsIsDrawnInBothViews() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: Fixture.url("03-two-column-social-science"), pageCount: 17)
        let shared = ReadingHighlights()
        let reflowed = ReflowedReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        await reflowed.load(page: 5)
        let items = reflowed.items[5] ?? []
        let pair = try #require(zip(items, items.dropFirst()).first { first, second in
            first.kind == .paragraph && second.kind == .paragraph && first.breaks.isEmpty && second.breaks.isEmpty
                && first.text.split(separator: " ").count >= 20 && second.text.split(separator: " ").count >= 20 && !first.text.hasSuffix("-")
        })
        let quote = (pair.0.text.split(separator: " ").suffix(6) + pair.1.text.split(separator: " ").prefix(6)).joined(separator: " ")
        shared.marks = [snapshot(TextAnchor(quoted: quote, before: "", after: "", pageIndex: 5), paper: paper.id, color: .sage)]
        let head = try #require(reflowed.marks(for: pair.0).first)
        let tail = try #require(reflowed.marks(for: pair.1).first)
        #expect(NSMaxRange(head.range) == (pair.0.text as NSString).length)
        #expect(tail.range.location == 0)
        #expect(head.range.length > 10 && tail.range.length > 10)

        let column = ColumnReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        column.show(ReadingPosition(pageIndex: 5, anchor: nil, mode: .column))
        try await settle(column)
        await column.refreshMarks()
        let rects = try #require(column.marks.first?.rects)
        #expect(rects.contains { pair.0.bounds.insetBy(dx: -6, dy: -6).intersects($0) })
        #expect(rects.contains { pair.1.bounds.insetBy(dx: -6, dy: -6).intersects($0) })
    }

    @Test func aHighlightAcrossAPageBreakIsDrawnOnBothPagesInBothViews() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: Fixture.url("01-two-column-ecology"), pageCount: 14)
        let shared = ReadingHighlights()
        let reflowed = ReflowedReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        for page in 1..<8 { await reflowed.load(page: page) }
        let carried = (1..<7).flatMap { reflowed.items[$0] ?? [] }.first { $0.kind == .paragraph && !$0.breaks.isEmpty }
        let item = try #require(carried, "No paragraph runs over a page break")
        let cut = try #require(item.breaks.first)
        let lead = item.text.prefix(cut.offset).split(separator: " ").dropLast().suffix(5).joined(separator: " ")
        let trail = item.text.dropFirst(cut.offset).split(separator: " ").dropFirst().prefix(5).joined(separator: " ")
        let from = try #require(item.text.range(of: lead, options: .backwards, range: item.text.startIndex..<item.text.index(item.text.startIndex, offsetBy: cut.offset)))
        let to = try #require(item.text.range(of: trail, range: from.upperBound..<item.text.endIndex))
        let wanted = from.lowerBound..<to.upperBound
        let quote = String(item.text[wanted])
        let first = cut.pageIndex - 1
        shared.marks = [snapshot(TextAnchor(quoted: quote, before: "", after: "", pageIndex: first), paper: paper.id)]
        #expect(reflowed.marks(for: item).first?.range == NSRange(wanted, in: item.text))

        let column = ColumnReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        column.show(ReadingPosition(pageIndex: first, anchor: nil, mode: .column))
        try await settle(column)
        await column.refreshMarks()
        #expect(column.marks.first?.rects.isEmpty == false, "Nothing drawn on the first page for \(quote)")
        let next = ColumnReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        next.show(ReadingPosition(pageIndex: cut.pageIndex, anchor: nil, mode: .column))
        try await settle(next)
        await next.refreshMarks()
        #expect(next.marks.first?.rects.isEmpty == false, "Nothing drawn on the second page for \(quote)")
    }

    @Test func aColumnSelectionThatRunsAgainstReadingOrderIsStillDrawnInReflowedView() async throws {
        let paper = PaperHandle(id: PaperID(), fileURL: Fixture.url("01-two-column-ecology"), pageCount: 14)
        let shared = ReadingHighlights()
        let reflowed = ReflowedReadingModel(paper: paper, extractor: TextExtractionChain.make(), renderer: PageImageRenderer(), events: silent, highlights: shared)
        await reflowed.load(page: 6)
        let prose = (reflowed.items[6] ?? []).filter { $0.kind == .paragraph && $0.breaks.isEmpty && $0.text.split(separator: " ").count >= 30 }
        try #require(prose.count >= 2)
        let later = prose[1].text.split(separator: " ")[4..<14].joined(separator: " ")
        let earlier = prose[0].text.split(separator: " ")[4..<14].joined(separator: " ")
        shared.marks = [snapshot(TextAnchor(quoted: later + " " + earlier, before: "", after: "", pageIndex: 6), paper: paper.id)]
        let first = try #require(reflowed.marks(for: prose[0]).first)
        let second = try #require(reflowed.marks(for: prose[1]).first)
        #expect((prose[0].text as NSString).substring(with: first.range) == earlier)
        #expect((prose[1].text as NSString).substring(with: second.range) == later)
    }
}
