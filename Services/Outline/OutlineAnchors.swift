// Turns outline items into entries, anchoring each to its heading block and finding the current one.
import Foundation
import OSLog

struct OutlineItem: Sendable, Equatable {
    var title: String
    var level: Int
    var pageIndex: Int
}

struct OutlineAnchors: Sendable {
    let extractor: (any TextExtracting)?

    static func normalized(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    static func anchor(for block: TextBlock, pageIndex: Int) -> TextAnchor {
        TextAnchor(quoted: String(block.text.prefix(120)), before: "", after: "", pageIndex: pageIndex)
    }

    static func currentID(in entries: [OutlineEntry], at anchor: TextAnchor?, page: PageText?) -> Int? {
        guard let anchor else { return nil }
        var current = entries.last { $0.pageIndex < anchor.pageIndex }?.id
        guard let page else { return current }
        let text = normalized(page.blocks.sorted { $0.order < $1.order }.map(\.text).joined())
        let position = offset(of: anchor.quoted, in: text) ?? 0
        for entry in entries where entry.pageIndex == anchor.pageIndex {
            guard let start = offset(of: entry.anchor?.quoted ?? entry.title, in: text), start <= position else { continue }
            current = entry.id
        }
        return current
    }

    func entries(from items: [OutlineItem], in document: DocumentHandle) async -> [OutlineEntry] {
        var pages: [Int: PageText] = [:]
        var entries: [OutlineEntry] = []
        for (index, item) in items.enumerated() {
            if pages[item.pageIndex] == nil, let page = await page(item.pageIndex, of: document) {
                pages[item.pageIndex] = page
            }
            let block = pages[item.pageIndex].flatMap { OutlineAnchors.block(titled: item.title, in: $0) }
            entries.append(OutlineEntry(
                id: index,
                title: item.title,
                level: item.level,
                pageIndex: item.pageIndex,
                anchor: block.map { OutlineAnchors.anchor(for: $0, pageIndex: item.pageIndex) }
            ))
        }
        return entries
    }

    func page(_ index: Int, of document: DocumentHandle) async -> PageText? {
        guard let extractor else { return nil }
        do {
            return try await extractor.extract(page: index, of: document)
        } catch {
            Logger(subsystem: "com.carstensingh.margin", category: "outline")
                .info("Page \(index) not read for the outline: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    private static func block(titled title: String, in page: PageText) -> TextBlock? {
        let wanted = normalized(title)
        guard !wanted.isEmpty else { return nil }
        let blocks = page.blocks.sorted { $0.order < $1.order }
        let matches = blocks.filter { block in
            let text = normalized(block.text)
            return !text.isEmpty && (text.hasPrefix(wanted) || text.hasSuffix(wanted)) && text.count <= wanted.count + 12
        }
        return matches.first { $0.kind == .heading } ?? matches.first
    }

    private static func offset(of text: String, in pageText: String) -> Int? {
        let wanted = normalized(text)
        if wanted.isEmpty { return 0 }
        guard let range = pageText.range(of: wanted) else { return nil }
        return pageText.distance(from: pageText.startIndex, to: range.lowerBound)
    }
}
