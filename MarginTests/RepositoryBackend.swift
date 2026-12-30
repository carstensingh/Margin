// Test support: builds the repositories on real in-memory SwiftData or on the fakes, plus sample drafts.
import Foundation
@testable import Margin

enum RepositoryBackend: String, CaseIterable, Sendable {
    case swiftData
    case inMemory

    func make() throws -> RepositorySet {
        switch self {
        case .swiftData:
            RepositorySet(container: try ModelContainerFactory.make(inMemory: true))
        case .inMemory:
            InMemoryLibrary().repositories
        }
    }
}

extension PaperDraft {
    static func sample(_ title: String = "Seed dispersal", shelves: [ShelfID] = []) -> PaperDraft {
        PaperDraft(
            title: title,
            authors: ["A. Author"],
            year: 2021,
            journal: "Ecology and Evolution",
            doi: "10.1000/example",
            metadataSource: .crossref,
            fileName: "\(title).pdf",
            fileType: .pdf,
            license: "CC BY 4.0",
            shelfIDs: shelves
        )
    }
}

extension HighlightDraft {
    static func sample(on paper: PaperID, page: Int = 0, quoted: String = "seed coat") -> HighlightDraft {
        HighlightDraft(
            paperID: paper,
            anchor: TextAnchor(quoted: quoted, before: "of the", after: "must be", pageIndex: page),
            section: "Introduction",
            color: .yellow,
            note: nil
        )
    }
}

extension BookmarkDraft {
    static func sample(page: Int = 3) -> BookmarkDraft {
        BookmarkDraft(pageIndex: page, anchorText: "The role of carnivorous", anchorBefore: "worldwide.", readingMode: .reflowed)
    }
}
