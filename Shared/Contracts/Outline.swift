// Outline contract: entries of the reader's section list and the provider chain that builds them.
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
