// SwiftData model for a topic shelf that holds many papers, each on many shelves.
import Foundation
import SwiftData

@Model
final class Shelf {
    @Attribute(.unique) var id: UUID
    var name: String
    var sortOrder: Int
    var papers: [Paper]

    init(id: UUID = UUID(), name: String, sortOrder: Int) {
        self.id = id
        self.name = name
        self.sortOrder = sortOrder
        self.papers = []
    }

    var snapshot: ShelfSnapshot {
        ShelfSnapshot(id: ShelfID(id), name: name, sortOrder: sortOrder, paperCount: papers.count)
    }
}
