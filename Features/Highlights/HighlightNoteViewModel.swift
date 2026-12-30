// View model of the note sheet: edits a highlight's color, section and note, or removes it.
import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class HighlightNoteViewModel: Identifiable {
    let id: HighlightID
    let quote: String
    let pageLabel: String
    var color: HighlightColor
    var section: String
    var note: String
    private(set) var failure: UserMessage?

    @ObservationIgnored private let original: HighlightSnapshot
    @ObservationIgnored private let highlights: any HighlightRepository
    @ObservationIgnored private let colors: any HighlightColorRemembering
    @ObservationIgnored private let done: @MainActor () -> Void

    init(
        highlight: HighlightSnapshot,
        highlights: any HighlightRepository,
        colors: any HighlightColorRemembering,
        done: @escaping @MainActor () -> Void
    ) {
        id = highlight.id
        quote = HighlightFormatting.quote(highlight)
        pageLabel = "Page \(highlight.anchor.pageIndex + 1)"
        color = highlight.color
        section = highlight.section ?? ""
        note = highlight.note ?? ""
        original = highlight
        self.highlights = highlights
        self.colors = colors
        self.done = done
    }

    func cancel() {
        done()
    }

    func dismissFailure() {
        failure = nil
    }

    func save() async {
        let section = cleaned(self.section)
        let note = cleaned(self.note)
        do {
            if color != original.color {
                try await highlights.update(id, .color(color))
                colors.lastColor = color
            }
            if section != original.section {
                try await highlights.update(id, .section(section))
            }
            if note != original.note {
                try await highlights.update(id, .note(note))
            }
            done()
        } catch {
            Logger(subsystem: "com.carstensingh.margin", category: "highlights").error("Highlight could not be saved: \(error)")
            failure = UserMessage(title: "Highlight can't be saved", detail: nil)
        }
    }

    func remove() async {
        do {
            try await highlights.delete(id)
            done()
        } catch {
            Logger(subsystem: "com.carstensingh.margin", category: "highlights").error("Highlight could not be removed: \(error)")
            failure = UserMessage(title: "Highlight can't be removed", detail: nil)
        }
    }

    private func cleaned(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
