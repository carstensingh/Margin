// Test support that builds the library flow on fakes, temporary folders and a private defaults suite.
import Foundation
@testable import Margin

@MainActor
struct LibraryTestEnvironment {
    let library = InMemoryLibrary()
    let repositories: RepositorySet
    let fileStore = TempPaperFileStore()
    let inbox: ImportInbox
    let textCache: TextCacheFileStore
    let router = RecordingLibraryRouter()
    let lookup = RecordingMetadataLookup()
    let services: LibraryServices
    let coordinator: LibraryCoordinator

    init() throws {
        repositories = library.repositories
        let suite = "margin.tests.\(UUID().uuidString)"
        inbox = ImportInbox(directory: try SamplePDF.folder())
        textCache = TextCacheFileStore(root: try SamplePDF.folder())
        let inspector = PDFFileInspector()
        let lookups = MetadataLookupTasks()
        services = LibraryServices(
            repositories: repositories,
            importer: FileImportService.live(
                papers: repositories.papers,
                fileStore: fileStore,
                inspector: inspector,
                inbox: inbox,
                lookup: lookup,
                lookups: lookups
            ),
            metadata: MetadataChain.sources(lookup: lookup),
            inspector: inspector,
            fileStore: fileStore,
            inbox: inbox,
            settings: AppSettings(suiteName: suite),
            shelfPreferences: ShelfPreferences(suiteName: suite),
            textCache: textCache,
            lookups: lookups
        )
        coordinator = LibraryCoordinator(services: services, router: router)
    }

    func addPaper(_ title: String, shelves: [ShelfID] = [], year: Int? = 2021) async throws -> PaperSnapshot {
        var draft = PaperDraft.sample(title, shelves: shelves)
        draft.year = year
        let id = try await repositories.papers.insert(draft)
        return try await paper(id)
    }

    func paper(_ id: PaperID) async throws -> PaperSnapshot {
        guard let paper = try await repositories.papers.paper(id) else {
            throw PersistenceError.notFound(id.rawValue)
        }
        return paper
    }

    func paper(_ id: PaperID, when isReady: (PaperSnapshot) -> Bool) async throws -> PaperSnapshot {
        for _ in 0..<400 {
            let found = try await paper(id)
            if isReady(found) { return found }
            try await Task.sleep(for: .milliseconds(5))
        }
        return try await paper(id)
    }

    func lookedUp(_ count: Int = 1) async throws {
        for _ in 0..<400 where await lookup.dois.count < count {
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    func importSample(named name: String = "sample.pdf", title: String? = nil, text: String = "Kelp forests") async throws -> PaperSnapshot {
        let url = try SamplePDF.write(named: name, title: title, text: text)
        let id = try await services.importer.importFile(at: url, to: [])
        return try await paper(id)
    }
}
