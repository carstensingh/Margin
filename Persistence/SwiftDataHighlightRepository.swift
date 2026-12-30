// Highlight repository facade over SwiftData: highlights of a paper in page order, with edits dated.
import Foundation
import SwiftData

actor SwiftDataHighlightRepository: HighlightRepository {
    private let container: ModelContainer
    private let broadcaster = RepositoryChangeBroadcaster()
    private let paperChanges: RepositoryChangeBroadcaster

    init(container: ModelContainer, paperChanges: RepositoryChangeBroadcaster) {
        self.container = container
        self.paperChanges = paperChanges
    }

    nonisolated var changes: AsyncStream<RepositoryChange> {
        broadcaster.stream()
    }

    func highlights(for paper: PaperID) throws -> [HighlightSnapshot] {
        guard let paperModel = try StoreSession(container).paper(paper) else { return [] }
        return paperModel.highlights
            .compactMap(\.snapshot)
            .sorted { ($0.anchor.pageIndex, $0.dateCreated) < ($1.anchor.pageIndex, $1.dateCreated) }
    }

    func insert(_ draft: HighlightDraft) throws -> HighlightID {
        let session = StoreSession(container)
        let paper = try session.requirePaper(draft.paperID)
        let now = Date.now
        let highlight = Highlight(
            paper: nil,
            quotedText: draft.anchor.quoted,
            textBefore: draft.anchor.before,
            textAfter: draft.anchor.after,
            pageIndex: draft.anchor.pageIndex,
            section: draft.section,
            color: draft.color,
            note: draft.note,
            dateCreated: now,
            dateModified: now
        )
        try session.insert(highlight)
        highlight.paper = paper
        try session.save()
        broadcaster.send(.inserted(highlight.id))
        paperChanges.send(.updated(draft.paperID.rawValue))
        return HighlightID(highlight.id)
    }

    func update(_ id: HighlightID, _ change: HighlightChange) throws {
        let session = StoreSession(container)
        let highlight = try session.requireHighlight(id)
        switch change {
        case .note(let note):
            highlight.note = note
        case .section(let section):
            highlight.section = section
        case .color(let color):
            highlight.color = color
        }
        highlight.dateModified = .now
        let paperID = highlight.paper?.id
        try session.save()
        broadcaster.send(.updated(id.rawValue))
        if let paperID {
            paperChanges.send(.updated(paperID))
        }
    }

    func delete(_ id: HighlightID) throws {
        let session = StoreSession(container)
        let highlight = try session.requireHighlight(id)
        let paperID = highlight.paper?.id
        session.context.delete(highlight)
        try session.save()
        broadcaster.send(.deleted(id.rawValue))
        if let paperID {
            paperChanges.send(.updated(paperID))
        }
    }
}
