// Observable state shared by the reader and both reading views: saved highlights and the live selection.
import CoreGraphics
import Foundation
import Observation

struct ReadingSelection: Equatable, Sendable {
    var source: String
    var anchor: TextAnchor
    var frame: CGRect
    var gapAbove: CGFloat = 4
    var gapBelow: CGFloat = 20
}

@MainActor
@Observable
final class ReadingHighlights {
    var marks: [HighlightSnapshot] = []
    private(set) var selection: ReadingSelection?
    private(set) var isScrolling = false
    private(set) var refresh = 0
    @ObservationIgnored var onTap: (HighlightID) -> Void = { _ in }
    @ObservationIgnored var onLeftLanding: () -> Void = {}
    @ObservationIgnored var landings = 0
    @ObservationIgnored var onCrop: (ReadingCrop) -> Void = { _ in }
    @ObservationIgnored var pendingFocus: PageRect?

    func takeFocus(page: Int) -> CGRect? {
        guard let focus = pendingFocus, focus.pageIndex == page else { return nil }
        pendingFocus = nil
        return focus.rect
    }

    func select(_ selection: ReadingSelection) {
        self.selection = selection
    }

    func deselect(source: String) {
        if selection?.source == source {
            selection = nil
        }
    }

    func clearSelection() {
        selection = nil
    }

    func scrollBegan() {
        guard selection != nil else { return }
        isScrolling = true
    }

    func scrollEnded() {
        guard isScrolling else { return }
        isScrolling = false
        refresh += 1
    }
}
