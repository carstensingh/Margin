// Shared in-memory state behind the four fake repositories, so their relations stay consistent.
import Foundation
@testable import Margin

actor InMemoryLibrary {
    nonisolated let paperChanges = RepositoryChangeBroadcaster()
    nonisolated let shelfChanges = RepositoryChangeBroadcaster()
    nonisolated let highlightChanges = RepositoryChangeBroadcaster()
    nonisolated let bookmarkChanges = RepositoryChangeBroadcaster()

    private var papers: [PaperID: PaperSnapshot] = [:]
    private var shelves: [ShelfID: ShelfSnapshot] = [:]
    private var highlights: [HighlightID: HighlightSnapshot] = [:]
    private var bookmarks: [PaperID: BookmarkSnapshot] = [:]

    func papers(sortedBy sort: PaperSort) -> [PaperSnapshot] {
        papers.values.map(completed).sorted(by: sort.areInOrder)
    }

    func papers(on shelf: ShelfID) throws -> [PaperSnapshot] {
        try requireShelf(shelf)
        return papers.values.filter { $0.shelfIDs.contains(shelf) }.map(completed).sorted(by: PaperSort.dateAdded.areInOrder)
    }

    func paper(_ id: PaperID) -> PaperSnapshot? {
        papers[id].map(completed)
    }

    func insertPaper(_ draft: PaperDraft) throws -> PaperID {
        try draft.shelfIDs.forEach(requireShelf)
        let id = PaperID()
        papers[id] = PaperSnapshot(
            id: id,
            title: draft.title,
            authors: draft.authors,
            year: draft.year,
            journal: draft.journal,
            doi: draft.doi,
            metadataSource: draft.metadataSource,
            fileName: draft.fileName,
            fileType: draft.fileType,
            license: draft.license,
            dateAdded: .now,
            lastOpened: nil,
            preferredReadingMode: .reflowed,
            shelfIDs: draft.shelfIDs,
            highlightCount: 0,
            hasBookmark: false
        )
        paperChanges.send(.inserted(id.rawValue))
        announceShelves(draft.shelfIDs)
        return id
    }

    func updatePaper(_ id: PaperID, _ change: PaperChange) throws {
        var paper = try requirePaper(id)
        var affectedShelves: [ShelfID] = []
        switch change {
        case .metadata(let metadata):
            guard paper.metadataSource != .edited, metadata.providesAnything else { return }
            if let title = metadata.title, !title.isEmpty {
                paper.title = title
            }
            if !metadata.authors.isEmpty {
                paper.authors = metadata.authors
            }
            if let journal = metadata.journal, !journal.isEmpty {
                paper.journal = journal
            }
            if let year = metadata.year {
                paper.year = year
            }
            paper.metadataSource = metadata.source
            affectedShelves = paper.shelfIDs
        case .details(let details):
            let changesOnlyDOI = details.title == paper.title && details.authors == paper.authors
                && details.journal == paper.journal && details.year == paper.year
            paper.title = details.title
            paper.authors = details.authors
            paper.journal = details.journal
            paper.year = details.year
            paper.doi = details.doi
            if !changesOnlyDOI {
                paper.metadataSource = .edited
            }
            affectedShelves = paper.shelfIDs
        case .lastOpened(let date):
            paper.lastOpened = date
        case .preferredReadingMode(let mode):
            paper.preferredReadingMode = mode
        case .shelves(let shelfIDs):
            try shelfIDs.forEach(requireShelf)
            affectedShelves = Array(Set(paper.shelfIDs).symmetricDifference(shelfIDs))
            paper.shelfIDs = shelfIDs
        }
        papers[id] = paper
        paperChanges.send(.updated(id.rawValue))
        announceShelves(affectedShelves)
    }

    func deletePaper(_ id: PaperID) throws {
        let paper = try requirePaper(id)
        papers[id] = nil
        bookmarks[id] = nil
        highlights = highlights.filter { $0.value.paperID != id }
        paperChanges.send(.deleted(id.rawValue))
        announceShelves(paper.shelfIDs)
    }

    func allShelves() -> [ShelfSnapshot] {
        shelves.values.map(completed).sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
    }

    func insertShelf(name: String) -> ShelfID {
        let id = ShelfID()
        let lastOrder = shelves.values.map(\.sortOrder).max() ?? -1
        shelves[id] = ShelfSnapshot(id: id, name: name, sortOrder: lastOrder + 1, paperCount: 0)
        shelfChanges.send(.inserted(id.rawValue))
        return id
    }

    func renameShelf(_ id: ShelfID, to name: String) throws {
        try requireShelf(id)
        shelves[id]?.name = name
        shelfChanges.send(.updated(id.rawValue))
    }

    func reorderShelves(_ ids: [ShelfID]) throws {
        try ids.forEach(requireShelf)
        let unlisted = allShelves().map(\.id).filter { !ids.contains($0) }
        for (index, id) in (ids + unlisted).enumerated() {
            shelves[id]?.sortOrder = index
        }
        for id in ids {
            shelfChanges.send(.updated(id.rawValue))
        }
    }

    func deleteShelf(_ id: ShelfID) throws {
        try requireShelf(id)
        shelves[id] = nil
        let shelved = papers.values.filter { $0.shelfIDs.contains(id) }.map(\.id)
        for paperID in shelved {
            papers[paperID]?.shelfIDs.removeAll { $0 == id }
        }
        shelfChanges.send(.deleted(id.rawValue))
        for paperID in shelved {
            paperChanges.send(.updated(paperID.rawValue))
        }
    }

    func add(paper: PaperID, to shelf: ShelfID) throws {
        try requireShelf(shelf)
        let snapshot = try requirePaper(paper)
        guard !snapshot.shelfIDs.contains(shelf) else { return }
        papers[paper]?.shelfIDs.append(shelf)
        shelfChanges.send(.updated(shelf.rawValue))
        paperChanges.send(.updated(paper.rawValue))
    }

    func remove(paper: PaperID, from shelf: ShelfID) throws {
        try requireShelf(shelf)
        let snapshot = try requirePaper(paper)
        guard snapshot.shelfIDs.contains(shelf) else { return }
        papers[paper]?.shelfIDs.removeAll { $0 == shelf }
        shelfChanges.send(.updated(shelf.rawValue))
        paperChanges.send(.updated(paper.rawValue))
    }

    func highlights(for paper: PaperID) -> [HighlightSnapshot] {
        highlights.values
            .filter { $0.paperID == paper }
            .sorted { ($0.anchor.pageIndex, $0.dateCreated) < ($1.anchor.pageIndex, $1.dateCreated) }
    }

    func insertHighlight(_ draft: HighlightDraft) throws -> HighlightID {
        _ = try requirePaper(draft.paperID)
        let id = HighlightID()
        let now = Date.now
        highlights[id] = HighlightSnapshot(
            id: id,
            paperID: draft.paperID,
            anchor: draft.anchor,
            section: draft.section,
            color: draft.color,
            note: draft.note,
            dateCreated: now,
            dateModified: now
        )
        highlightChanges.send(.inserted(id.rawValue))
        paperChanges.send(.updated(draft.paperID.rawValue))
        return id
    }

    func updateHighlight(_ id: HighlightID, _ change: HighlightChange) throws {
        guard var highlight = highlights[id] else { throw PersistenceError.notFound(id.rawValue) }
        switch change {
        case .note(let note):
            highlight.note = note
        case .section(let section):
            highlight.section = section
        case .color(let color):
            highlight.color = color
        }
        highlight.dateModified = .now
        highlights[id] = highlight
        highlightChanges.send(.updated(id.rawValue))
        paperChanges.send(.updated(highlight.paperID.rawValue))
    }

    func deleteHighlight(_ id: HighlightID) throws {
        guard let highlight = highlights[id] else { throw PersistenceError.notFound(id.rawValue) }
        highlights[id] = nil
        highlightChanges.send(.deleted(id.rawValue))
        paperChanges.send(.updated(highlight.paperID.rawValue))
    }

    func bookmark(for paper: PaperID) -> BookmarkSnapshot? {
        bookmarks[paper]
    }

    func placeBookmark(_ draft: BookmarkDraft, for paper: PaperID) throws -> BookmarkID {
        _ = try requirePaper(paper)
        let existing = bookmarks[paper]?.id
        let id = existing ?? BookmarkID()
        bookmarks[paper] = BookmarkSnapshot(
            id: id,
            paperID: paper,
            pageIndex: draft.pageIndex,
            anchorText: draft.anchorText,
            anchorBefore: draft.anchorBefore,
            readingMode: draft.readingMode,
            datePlaced: .now
        )
        bookmarkChanges.send(existing == nil ? .inserted(id.rawValue) : .updated(id.rawValue))
        paperChanges.send(.updated(paper.rawValue))
        return id
    }

    func clearBookmark(for paper: PaperID) throws {
        _ = try requirePaper(paper)
        guard let bookmark = bookmarks[paper] else { return }
        bookmarks[paper] = nil
        bookmarkChanges.send(.deleted(bookmark.id.rawValue))
        paperChanges.send(.updated(paper.rawValue))
    }

    private func announceShelves(_ ids: [ShelfID]) {
        for id in ids {
            shelfChanges.send(.updated(id.rawValue))
        }
    }

    private func completed(_ paper: PaperSnapshot) -> PaperSnapshot {
        var result = paper
        result.highlightCount = highlights.values.filter { $0.paperID == paper.id }.count
        result.hasBookmark = bookmarks[paper.id] != nil
        return result
    }

    private func completed(_ shelf: ShelfSnapshot) -> ShelfSnapshot {
        var result = shelf
        result.paperCount = papers.values.filter { $0.shelfIDs.contains(shelf.id) }.count
        return result
    }

    private func requirePaper(_ id: PaperID) throws -> PaperSnapshot {
        guard let paper = papers[id] else { throw PersistenceError.notFound(id.rawValue) }
        return paper
    }

    private func requireShelf(_ id: ShelfID) throws {
        guard shelves[id] != nil else { throw PersistenceError.notFound(id.rawValue) }
    }
}

extension InMemoryLibrary {
    nonisolated var repositories: RepositorySet {
        RepositorySet(
            papers: InMemoryPaperRepository(library: self),
            shelves: InMemoryShelfRepository(library: self),
            highlights: InMemoryHighlightRepository(library: self),
            bookmarks: InMemoryBookmarkRepository(library: self)
        )
    }
}
