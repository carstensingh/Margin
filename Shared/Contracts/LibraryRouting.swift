// Routing seam the library feature calls to open a paper's reader or highlights list.
import Foundation

@MainActor
protocol LibraryRouting: AnyObject {
    func showReader(_ id: PaperID)
    func showHighlights(_ id: PaperID)
}
