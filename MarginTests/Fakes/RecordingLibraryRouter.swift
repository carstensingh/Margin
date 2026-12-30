// Fake library router that records every route it is asked to show.
import Foundation
@testable import Margin

@MainActor
final class RecordingLibraryRouter: LibraryNavigating {
    private(set) var readers: [PaperID] = []
    private(set) var highlights: [PaperID] = []
    private(set) var routes: [LibraryRoute] = []
    private(set) var popCount = 0

    func showReader(_ id: PaperID) {
        readers.append(id)
    }

    func showHighlights(_ id: PaperID) {
        highlights.append(id)
    }

    func push(_ route: LibraryRoute) {
        routes.append(route)
    }

    func pop() {
        popCount += 1
    }
}
