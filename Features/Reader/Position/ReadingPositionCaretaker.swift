// Memento caretaker that keeps the reading positions saved before programmatic jumps, newest last.
import Foundation

struct ReadingPositionCaretaker: Sendable, Equatable {
    private(set) var saved: [ReadingPosition] = []
    let limit: Int

    init(limit: Int = 32) {
        self.limit = max(limit, 1)
    }

    var isEmpty: Bool {
        saved.isEmpty
    }

    mutating func save(_ position: ReadingPosition) {
        guard saved.last != position else { return }
        saved.append(position)
        if saved.count > limit {
            saved.removeFirst(saved.count - limit)
        }
    }

    mutating func restore() -> ReadingPosition? {
        saved.popLast()
    }

    mutating func clear() {
        saved.removeAll()
    }
}
