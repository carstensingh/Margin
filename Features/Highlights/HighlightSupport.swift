// Highlight helpers: the section finder for new highlights and the remembered last highlight color.
import Foundation
import OSLog

protocol HighlightSectionFinding: Sendable {
    func section(for anchor: TextAnchor, in document: DocumentHandle) async -> String?
}

struct HighlightSectionFinder: HighlightSectionFinding {
    let extractor: any TextExtracting
    let anchoring: any TextAnchoring
    var reach = 6

    func section(for anchor: TextAnchor, in document: DocumentHandle) async -> String? {
        var pages: [PageText] = []
        let first = max(anchor.pageIndex - reach, 0)
        for page in stride(from: anchor.pageIndex, through: first, by: -1) {
            do {
                pages.append(try await extractor.extract(page: page, of: document))
            } catch {
                Logger(subsystem: "com.carstensingh.margin", category: "highlights").error("Section lookup skipped page \(page): \(error)")
                continue
            }
            if let found = anchoring.section(for: anchor, pages: pages) {
                return found
            }
        }
        return nil
    }
}

protocol HighlightColorRemembering: Sendable {
    var lastColor: HighlightColor { get nonmutating set }
}

struct DefaultsHighlightColorMemory: HighlightColorRemembering {
    let suiteName: String?

    init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    var lastColor: HighlightColor {
        get { defaults.string(forKey: "highlights.lastColor").flatMap(HighlightColor.init(rawValue:)) ?? .yellow }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "highlights.lastColor") }
    }
}

enum HighlightFormatting {
    static func quote(_ highlight: HighlightSnapshot) -> String {
        highlight.anchor.quoted.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func meta(_ highlight: HighlightSnapshot) -> String {
        let page = highlight.anchor.pageIndex + 1
        guard let section = highlight.section, !section.isEmpty else { return "Page \(page)" }
        return "\(section) · page \(page)"
    }

    static func plainText(_ highlights: [HighlightSnapshot]) -> String {
        highlights.map { highlight in
            var lines = ["\u{201C}\(quote(highlight))\u{201D}"]
            if let note = highlight.note, !note.isEmpty { lines.append(note) }
            lines.append(meta(highlight))
            return lines.joined(separator: "\n")
        }
        .joined(separator: "\n\n")
    }

    static func sorted(_ highlights: [HighlightSnapshot]) -> [HighlightSnapshot] {
        highlights.sorted {
            if $0.anchor.pageIndex != $1.anchor.pageIndex { return $0.anchor.pageIndex < $1.anchor.pageIndex }
            return $0.dateCreated < $1.dateCreated
        }
    }
}
