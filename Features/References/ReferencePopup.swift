// The popup's content and the resolver that builds it from a mention or a tapped crop.
import CoreGraphics
import Foundation

struct ReferencePopup: Identifiable, Equatable, Sendable {
    enum Kind: Sendable, Equatable {
        case figure
        case table
        case equation
        case page
    }

    var id = UUID()
    var kind: Kind
    var title: String
    var pageIndex: Int
    var bounds: CGRect?
    var caption: String?
    var action: String?
}

struct FigureEntry: Identifiable, Equatable, Sendable {
    var id: Int
    var label: String
    var popup: ReferencePopup
}

struct FigureCandidate: Sendable {
    var page: Int
    var order: Int
    var label: String
    var popup: ReferencePopup
}

struct ReferenceResolver: Sendable {
    let locator: any ReferenceLocating
    let extractor: any TextExtracting
    let renderer: PageImageRenderer

    init(extractor: any TextExtracting, renderer: PageImageRenderer = PageImageRenderer()) {
        self.locator = ReferenceLocatorChain.make(extractor: extractor, pages: renderer)
        self.extractor = extractor
        self.renderer = renderer
    }

    init(locator: any ReferenceLocating, extractor: any TextExtracting, renderer: PageImageRenderer = PageImageRenderer()) {
        self.locator = locator
        self.extractor = extractor
        self.renderer = renderer
    }

    func popup(for mention: ReferenceMention, in document: DocumentHandle) async -> ReferencePopup {
        switch await locator.locate(mention, in: document) {
        case .found(let kind, let pageIndex, let bounds):
            let page = try? await extractor.extract(page: pageIndex, of: document)
            return ReferencePopup(
                kind: kind == .table ? .table : .figure,
                title: Self.title(mention.label, page: pageIndex),
                pageIndex: pageIndex,
                bounds: bounds,
                caption: await caption(for: mention, near: page, in: document),
                action: kind == .table ? "Go to table" : "Go to figure"
            )
        case .unknown(let pageIndex):
            return ReferencePopup(
                kind: .page,
                title: Self.title(mention.label, page: pageIndex),
                pageIndex: pageIndex,
                bounds: nil,
                caption: nil,
                action: "Go to page \(pageIndex + 1)"
            )
        }
    }

    private func caption(for mention: ReferenceMention, near page: PageText?, in document: DocumentHandle) async -> String? {
        if let here = page.flatMap({ CaptionHandler.caption(for: mention, in: $0) }) { return here.text }
        guard let home = page?.pageIndex else { return nil }
        for other in [home - 1, home + 1, home - 2, home + 2, home - 3, home + 3] where other >= 0 {
            guard let text = try? await extractor.extract(page: other, of: document) else { continue }
            if let found = CaptionHandler.caption(for: mention, in: text) { return found.text }
        }
        return nil
    }

    func popup(for crop: ReadingCrop) -> ReferencePopup? {
        switch crop.kind {
        case .figure, .table:
            let name = crop.kind == .table ? "Table" : "Figure"
            let label = crop.caption.flatMap(ReferenceLabel.label(ofCaption:)) ?? name
            return ReferencePopup(
                kind: crop.kind == .table ? .table : .figure,
                title: Self.title(label, page: crop.pageIndex),
                pageIndex: crop.pageIndex,
                bounds: crop.bounds,
                caption: crop.caption,
                action: nil
            )
        case .equation:
            let label = ReferenceLabel.equationNumber(in: crop.text).map { "Equation \($0)" } ?? "Equation"
            return ReferencePopup(kind: .equation, title: Self.title(label, page: crop.pageIndex), pageIndex: crop.pageIndex, bounds: crop.bounds, caption: nil, action: nil)
        default:
            return nil
        }
    }

    func entries(in paper: PaperHandle, progress: (@MainActor ([FigureEntry]) -> Void)? = nil) async -> [FigureEntry] {
        let document = DocumentHandle(paperID: paper.id, fileURL: paper.fileURL)
        var listed: [FigureCandidate] = []
        var labels: Set<String> = []
        var loose: [(page: Int, block: TextBlock)] = []
        var reported: [FigureEntry] = []
        for pageIndex in 0..<paper.pageCount {
            guard !Task.isCancelled else { break }
            guard let page = try? await extractor.extract(page: pageIndex, of: document) else { continue }
            for block in page.blocks.sorted(by: { $0.order < $1.order }) {
                if block.kind == .figure || block.kind == .table {
                    loose.append((pageIndex, block))
                }
                guard block.kind == .caption, let label = ReferenceLabel.label(ofCaption: block.text), labels.insert(label).inserted else { continue }
                let kind: ReferenceKind = label.hasPrefix("Table") ? .table : .figure
                var shown = await popup(for: ReferenceMention(kind: kind, label: label, pageIndex: pageIndex), in: document)
                guard shown.kind != .page else { continue }
                shown.caption = shown.caption ?? block.text
                listed.append(FigureCandidate(page: pageIndex, order: block.order, label: label, popup: shown))
            }
            let found = Self.ordered(listed, loose: loose.filter { $0.page < pageIndex })
            if let progress, found != reported {
                reported = found
                await progress(found)
            }
        }
        return Self.ordered(listed, loose: loose)
    }

    private static func ordered(_ captioned: [FigureCandidate], loose: [(page: Int, block: TextBlock)]) -> [FigureEntry] {
        var listed = captioned
        for (pageIndex, block) in loose {
            let taken = captioned.contains { $0.popup.pageIndex == pageIndex && $0.popup.bounds.map { $0.intersects(block.bounds) } == true }
            guard !taken else { continue }
            let name = block.kind == .table ? "Table" : "Figure"
            let shown = ReferencePopup(
                id: stableID(page: pageIndex, order: block.order),
                kind: block.kind == .table ? .table : .figure,
                title: title(name, page: pageIndex),
                pageIndex: pageIndex,
                bounds: block.bounds,
                caption: nil,
                action: "Go to \(name.lowercased())"
            )
            listed.append(FigureCandidate(page: pageIndex, order: block.order, label: name, popup: shown))
        }
        let sorted = listed.sorted { ($0.popup.pageIndex, $0.page, $0.order) < ($1.popup.pageIndex, $1.page, $1.order) }
        return sorted.enumerated().map { FigureEntry(id: $0.offset, label: $0.element.label, popup: $0.element.popup) }
    }

    private static func stableID(page: Int, order: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-4000-8000-%06d%06d", page, order)) ?? UUID()
    }

    func image(for popup: ReferencePopup, of url: URL) async -> CGImage? {
        let region = popup.bounds?.insetBy(dx: -2, dy: -2)
        let width = max(region?.width ?? 600, 1)
        let density = min(6, max(2, 3 * 370 / width))
        return await renderer.image(page: popup.pageIndex, of: url, region: region, background: .paper, pixelsPerPoint: density, maxPixels: 3000)
    }

    func thumbnail(for popup: ReferencePopup, of url: URL) async -> CGImage? {
        guard let region = popup.bounds else { return nil }
        let density = min(6, 168 / max(region.width, 1), 120 / max(region.height, 1))
        return await renderer.image(page: popup.pageIndex, of: url, region: region, background: .paper, pixelsPerPoint: density, maxPixels: 168)
    }

    private static func title(_ label: String, page: Int) -> String {
        "\(label) · page \(page + 1)"
    }
}
