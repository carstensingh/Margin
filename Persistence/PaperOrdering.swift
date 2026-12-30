// Orders paper snapshots for each PaperSort: newest added, most recently opened, or title A to Z.
import Foundation

extension PaperSort {
    func areInOrder(_ first: PaperSnapshot, _ second: PaperSnapshot) -> Bool {
        switch self {
        case .dateAdded:
            return first.dateAdded > second.dateAdded
        case .lastOpened:
            switch (first.lastOpened, second.lastOpened) {
            case let (a?, b?): return a > b
            case (.some, nil): return true
            case (nil, .some): return false
            case (nil, nil): return first.dateAdded > second.dateAdded
            }
        case .title:
            return first.title.localizedStandardCompare(second.title) == .orderedAscending
        }
    }
}

extension PaperMetadata {
    var providesAnything: Bool {
        !(title ?? "").isEmpty || !authors.isEmpty || !(journal ?? "").isEmpty || year != nil
    }
}
