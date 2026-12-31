// Facade over one ModelContext: typed lookups by ID and saving, with errors mapped to PersistenceError.
import Foundation
import OSLog
import SwiftData

struct StoreSession {
    let context: ModelContext
    private let logger = Logger(subsystem: "com.carstensingh.margin", category: "persistence")

    init(_ container: ModelContainer) {
        context = ModelContext(container)
        context.autosaveEnabled = false
    }

    func allPapers() throws(PersistenceError) -> [Paper] {
        try fetch(FetchDescriptor<Paper>())
    }

    func allShelves() throws(PersistenceError) -> [Shelf] {
        try fetch(FetchDescriptor<Shelf>())
    }

    func paper(_ id: PaperID) throws(PersistenceError) -> Paper? {
        let raw = id.rawValue
        return try fetch(FetchDescriptor<Paper>(predicate: #Predicate { $0.id == raw })).first
    }

    func shelf(_ id: ShelfID) throws(PersistenceError) -> Shelf? {
        let raw = id.rawValue
        return try fetch(FetchDescriptor<Shelf>(predicate: #Predicate { $0.id == raw })).first
    }

    func highlight(_ id: HighlightID) throws(PersistenceError) -> Highlight? {
        let raw = id.rawValue
        return try fetch(FetchDescriptor<Highlight>(predicate: #Predicate { $0.id == raw })).first
    }

    func bookmark(_ id: BookmarkID) throws(PersistenceError) -> Bookmark? {
        let raw = id.rawValue
        return try fetch(FetchDescriptor<Bookmark>(predicate: #Predicate { $0.id == raw })).first
    }

    func insert(_ paper: Paper) throws(PersistenceError) {
        guard try self.paper(PaperID(paper.id)) == nil else { throw .duplicate(paper.id) }
        context.insert(paper)
    }

    func insert(_ shelf: Shelf) throws(PersistenceError) {
        guard try self.shelf(ShelfID(shelf.id)) == nil else { throw .duplicate(shelf.id) }
        context.insert(shelf)
    }

    func insert(_ highlight: Highlight) throws(PersistenceError) {
        guard try self.highlight(HighlightID(highlight.id)) == nil else { throw .duplicate(highlight.id) }
        context.insert(highlight)
    }

    func insert(_ bookmark: Bookmark) throws(PersistenceError) {
        guard try self.bookmark(BookmarkID(bookmark.id)) == nil else { throw .duplicate(bookmark.id) }
        context.insert(bookmark)
    }

    func requirePaper(_ id: PaperID) throws(PersistenceError) -> Paper {
        guard let paper = try paper(id) else { throw .notFound(id.rawValue) }
        return paper
    }

    func requireShelf(_ id: ShelfID) throws(PersistenceError) -> Shelf {
        guard let shelf = try shelf(id) else { throw .notFound(id.rawValue) }
        return shelf
    }

    func requireHighlight(_ id: HighlightID) throws(PersistenceError) -> Highlight {
        guard let highlight = try highlight(id) else { throw .notFound(id.rawValue) }
        return highlight
    }

    func save() throws(PersistenceError) {
        do {
            try context.save()
        } catch {
            logger.error("Saving the store failed: \(error, privacy: .private)")
            throw .saveFailed
        }
    }

    private func fetch<Model: PersistentModel>(_ descriptor: FetchDescriptor<Model>) throws(PersistenceError) -> [Model] {
        do {
            return try context.fetch(descriptor)
        } catch {
            logger.error("Fetching from the store failed: \(error, privacy: .private)")
            throw .containerUnavailable
        }
    }
}
