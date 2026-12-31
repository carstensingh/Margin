// Paper repository facade over SwiftData: reads return snapshots, writes take drafts and changes.
import Foundation
import SwiftData

actor SwiftDataPaperRepository: PaperRepository {
    private let container: ModelContainer
    private let broadcaster: RepositoryChangeBroadcaster
    private let shelfChanges: RepositoryChangeBroadcaster

    init(container: ModelContainer, paperChanges: RepositoryChangeBroadcaster, shelfChanges: RepositoryChangeBroadcaster) {
        self.container = container
        self.broadcaster = paperChanges
        self.shelfChanges = shelfChanges
    }

    nonisolated var changes: AsyncStream<RepositoryChange> {
        broadcaster.stream()
    }

    func all(sortedBy sort: PaperSort) throws -> [PaperSnapshot] {
        try StoreSession(container).allPapers().map(\.snapshot).sorted(by: sort.areInOrder)
    }

    func papers(on shelf: ShelfID) throws -> [PaperSnapshot] {
        try StoreSession(container).requireShelf(shelf).papers.map(\.snapshot).sorted(by: PaperSort.dateAdded.areInOrder)
    }

    func paper(_ id: PaperID) throws -> PaperSnapshot? {
        try StoreSession(container).paper(id)?.snapshot
    }

    func insert(_ draft: PaperDraft) throws -> PaperID {
        let session = StoreSession(container)
        let shelves = try draft.shelfIDs.map(session.requireShelf)
        let paper = Paper(
            title: draft.title,
            authors: draft.authors,
            year: draft.year,
            journal: draft.journal,
            doi: draft.doi,
            metadataSource: draft.metadataSource,
            fileName: draft.fileName,
            fileType: draft.fileType,
            license: draft.license
        )
        try session.insert(paper)
        paper.shelves = shelves
        try session.save()
        broadcaster.send(.inserted(paper.id))
        announceShelves(shelves.map(\.id))
        return PaperID(paper.id)
    }

    func update(_ id: PaperID, _ change: PaperChange) throws {
        let session = StoreSession(container)
        let paper = try session.requirePaper(id)
        var affectedShelves: [UUID] = []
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
            affectedShelves = paper.shelves.map(\.id)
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
            affectedShelves = paper.shelves.map(\.id)
        case .lastOpened(let date):
            paper.lastOpened = date
        case .preferredReadingMode(let mode):
            paper.preferredReadingMode = mode
        case .shelves(let shelfIDs):
            let shelves = try shelfIDs.map(session.requireShelf)
            affectedShelves = Array(Set(paper.shelves.map(\.id)).symmetricDifference(shelves.map(\.id)))
            paper.shelves = shelves
        }
        try session.save()
        broadcaster.send(.updated(id.rawValue))
        announceShelves(affectedShelves)
    }

    func delete(_ id: PaperID) throws {
        let session = StoreSession(container)
        let paper = try session.requirePaper(id)
        let shelfIDs = paper.shelves.map(\.id)
        session.context.delete(paper)
        try session.save()
        broadcaster.send(.deleted(id.rawValue))
        announceShelves(shelfIDs)
    }

    private func announceShelves(_ ids: [UUID]) {
        for id in ids {
            shelfChanges.send(.updated(id))
        }
    }
}
