// Section outline seam: entries for the Contents list and the handler chain that produces them.
import Foundation

struct OutlineEntry: Sendable, Hashable, Identifiable {
    var id: Int
    var title: String
    var level: Int
    var pageIndex: Int
    var anchor: TextAnchor?
}

protocol OutlineProviding: Sendable {
    func outline(for document: DocumentHandle) async -> [OutlineEntry]
}

protocol OutlineHandler: OutlineProviding {
    var next: (any OutlineHandler)? { get }
}
