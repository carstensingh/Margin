// View model for Paper info: the paper, its shelves, file facts, DOI copy and DOI lookup.
import Foundation
import Observation
import UIKit

enum PaperField: String, Sendable, CaseIterable {
    case authors
    case journal
    case year
    case doi

    var title: String {
        switch self {
        case .authors: "Authors"
        case .journal: "Journal"
        case .year: "Year"
        case .doi: "DOI"
        }
    }
}

@MainActor
@Observable
final class FieldEditorModel: Identifiable {
    let field: PaperField
    let original: String
    var text: String

    init(field: PaperField, text: String) {
        self.field = field
        original = text
        self.text = text
    }

    var canSave: Bool {
        guard text != original else { return false }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return field != .year || trimmed.isEmpty || Int(trimmed) != nil
    }
}

@MainActor
@Observable
final class PaperInfoViewModel {
    let paperID: PaperID
    private(set) var paper: PaperSnapshot?
    private(set) var shelves: [ShelfSnapshot] = []
    private(set) var fileLine: String?
    private(set) var isDOICopied = false
    private(set) var isFindingInformation = false
    var editor: FieldEditorModel?
    @ObservationIgnored private let services: LibraryServices
    @ObservationIgnored private let coordinator: LibraryCoordinator
    @ObservationIgnored private let copy: @MainActor (String) -> Void
    @ObservationIgnored private let copiedDuration: Duration
    @ObservationIgnored private var copiedReset: Task<Void, Never>?
    @ObservationIgnored private var lookup: Task<Void, Never>?

    init(
        paperID: PaperID,
        services: LibraryServices,
        coordinator: LibraryCoordinator,
        copiedDuration: Duration = .milliseconds(1500),
        copy: @escaping @MainActor (String) -> Void = { UIPasteboard.general.string = $0 }
    ) {
        self.paperID = paperID
        self.services = services
        self.coordinator = coordinator
        self.copiedDuration = copiedDuration
        self.copy = copy
    }

    var showsFileName: Bool {
        paper?.metadataSource == .pdfAttributes || paper?.metadataSource == .fileName
    }

    var showsFindInformation: Bool {
        paper.map { $0.metadataSource != .edited } ?? false
    }

    var canFindInformation: Bool {
        paper?.doi != nil && !isFindingInformation
    }

    var fileName: String {
        PaperFormatting.displayFileName(paper?.fileName ?? "")
    }

    var fileURL: URL? {
        paper.map { services.fileStore.url(for: $0.fileName) }
    }

    var authorsValue: String? {
        PaperFormatting.cleaned(PaperFormatting.familyNames(paper?.authors ?? []))
    }

    var yearValue: String? {
        paper?.year.map(String.init)
    }

    var addedValue: String {
        paper.map { PaperFormatting.added($0.dateAdded) } ?? ""
    }

    var highlightsTitle: String {
        PaperFormatting.highlightsButton(paper?.highlightCount ?? 0)
    }

    func observe() async {
        await services.observeChanges { [weak self] in
            await self?.reload()
        }
    }

    func reload() async {
        do {
            paper = try await services.repositories.papers.paper(paperID)
            let onShelves = paper?.shelfIDs ?? []
            shelves = try await services.repositories.shelves.all().filter { onShelves.contains($0.id) }
            if fileLine == nil, let fileURL {
                fileLine = PaperFormatting.fileLine(try services.inspector.facts(at: fileURL))
            }
        } catch {
            services.record(error, "Paper info not loaded")
        }
    }

    @discardableResult
    func copyDOI() -> Task<Void, Never>? {
        guard let doi = paper?.doi, !isDOICopied else { return copiedReset }
        copy(doi)
        isDOICopied = true
        UIAccessibility.post(notification: .announcement, argument: "Copied")
        let duration = copiedDuration
        let reset = Task { [weak self] in
            do {
                try await Task.sleep(for: duration)
            } catch {
                return
            }
            self?.isDOICopied = false
        }
        copiedReset = reset
        return reset
    }

    @discardableResult
    func startFindingInformation() -> Task<Void, Never> {
        lookup?.cancel()
        let task = Task { [weak self] in
            guard let self else { return }
            await findInformation()
        }
        lookup = task
        return task
    }

    func stop() {
        copiedReset?.cancel()
        copiedReset = nil
        lookup?.cancel()
        lookup = nil
        isDOICopied = false
    }

    func edit(_ field: PaperField) {
        guard let paper else { return }
        let text: String
        switch field {
        case .authors: text = paper.authors.joined(separator: "\n")
        case .journal: text = paper.journal ?? ""
        case .year: text = paper.year.map(String.init) ?? ""
        case .doi: text = paper.doi ?? ""
        }
        editor = FieldEditorModel(field: field, text: text)
    }

    func save(_ edited: FieldEditorModel) async {
        guard let paper, edited.canSave else { return }
        let enteredDOI = DOIPattern.normalized(edited.text)
        if edited.field == .doi, let enteredDOI, !DOIPattern.isValid(enteredDOI) {
            editor = nil
            return
        }
        var details = PaperDetailsChange(
            title: paper.title,
            authors: paper.authors,
            journal: paper.journal,
            year: paper.year,
            doi: paper.doi
        )
        switch edited.field {
        case .authors: details.authors = PaperFormatting.authors(fromLines: edited.text)
        case .journal: details.journal = PaperFormatting.cleaned(edited.text)
        case .year: details.year = Int(edited.text.trimmingCharacters(in: .whitespacesAndNewlines))
        case .doi: details.doi = enteredDOI
        }
        do {
            try await services.repositories.papers.update(paperID, .details(details))
        } catch {
            services.record(error, "Paper details not saved")
        }
        editor = nil
        await reload()
    }

    func findInformation() async {
        guard let paper, let doi = paper.doi, showsFindInformation, !isFindingInformation else { return }
        isFindingInformation = true
        defer { isFindingInformation = false }
        let draft = PaperDraft(
            title: paper.title,
            authors: paper.authors,
            year: paper.year,
            journal: paper.journal,
            doi: doi,
            metadataSource: paper.metadataSource,
            fileName: paper.fileName,
            fileType: paper.fileType,
            license: paper.license,
            shelfIDs: paper.shelfIDs
        )
        let handle = DocumentHandle(paperID: paperID, fileURL: services.fileStore.url(for: paper.fileName))
        let document = OpenedDocument(handle: handle, title: nil, authors: [])
        let filled = await services.metadata.fill(draft, document: document, doi: doi)
        guard filled.metadataSource == .crossref, !Task.isCancelled else { return }
        let found = PaperMetadata(
            title: filled.title,
            authors: filled.authors,
            journal: filled.journal,
            year: filled.year,
            source: .crossref
        )
        do {
            try await services.repositories.papers.update(paperID, .metadata(found))
        } catch {
            services.record(error, "Paper details not updated")
        }
        await reload()
    }

    func open() {
        coordinator.openPaper(paperID)
    }

    func showHighlights() {
        coordinator.showHighlights(paperID)
    }

    func editShelves() {
        guard let paper else { return }
        coordinator.editShelves(of: paper)
    }

    func remove() {
        guard let paper else { return }
        coordinator.askToRemove(paper, popsOnConfirm: true)
    }
}
