// View model for the Import sheet: file facts, editable details, shelf choice and the import itself.
import Foundation
import Observation

enum ImportOrigin: Sendable, Equatable {
    case files
    case shared

    var title: String {
        switch self {
        case .files: "Files"
        case .shared: "Shared"
        }
    }
}

@MainActor
@Observable
final class ImportSheetViewModel: Identifiable {
    let url: URL
    let origin: ImportOrigin
    let facts: PDFFileFacts
    let shelves: ShelfSelectionModel
    var title: String
    var authors: String
    var year = ""
    var doi = ""
    private(set) var isAdding = false
    @ObservationIgnored private let services: LibraryServices
    @ObservationIgnored private weak var coordinator: LibraryCoordinator?
    @ObservationIgnored private let initialTitle: String
    @ObservationIgnored private let initialAuthors: String

    init(
        url: URL,
        origin: ImportOrigin,
        facts: PDFFileFacts,
        services: LibraryServices,
        coordinator: LibraryCoordinator? = nil
    ) {
        self.url = url
        self.origin = origin
        self.facts = facts
        self.services = services
        self.coordinator = coordinator
        shelves = ShelfSelectionModel(services: services)
        initialTitle = facts.title ?? url.deletingPathExtension().lastPathComponent
        initialAuthors = facts.authors.joined(separator: ", ")
        title = initialTitle
        authors = initialAuthors
    }

    var sourceLine: String {
        PaperFormatting.sourceLine(origin: origin.title, facts: facts)
    }

    var hasEdits: Bool {
        title != initialTitle || authors != initialAuthors || !year.isEmpty || !doi.isEmpty
    }

    func confirm() async {
        await coordinator?.completeImport(self)
    }

    func cancel() async {
        await coordinator?.cancelImport()
    }

    func add() async throws -> PaperID {
        isAdding = true
        defer { isAdding = false }
        let id = try await services.importer.importFile(at: url, to: shelves.orderedSelection)
        if hasEdits, let stored = try await services.repositories.papers.paper(id) {
            let details = PaperDetailsChange(
                title: title == initialTitle ? stored.title : PaperFormatting.cleaned(title) ?? stored.title,
                authors: authors == initialAuthors ? stored.authors : PaperFormatting.authors(fromList: authors),
                journal: stored.journal,
                year: Int(year.trimmingCharacters(in: .whitespaces)) ?? stored.year,
                doi: DOIPattern.entered(doi) ?? stored.doi
            )
            try await services.repositories.papers.update(id, .details(details))
        }
        return id
    }
}
