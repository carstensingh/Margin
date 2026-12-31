// Dependencies of the library flow as one injectable value: repositories, import, metadata, files and settings.
import Foundation
import OSLog

struct LibraryServices: Sendable {
    let repositories: RepositorySet
    let importer: any FileImporting
    let metadata: any MetadataSourceHandler
    let inspector: any PDFFileInspecting
    let fileStore: any PaperFileStoring
    let inbox: ImportInbox
    let settings: AppSettings
    let shelfPreferences: ShelfPreferences
    let textCache: TextCacheFileStore
    let lookups: MetadataLookupTasks

    func observeChanges(_ reload: @escaping @MainActor @Sendable () async -> Void) async {
        let paperChanges = repositories.papers.changes
        let shelfChanges = repositories.shelves.changes
        await reload()
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                for await _ in paperChanges { await reload() }
            }
            group.addTask {
                for await _ in shelfChanges { await reload() }
            }
        }
    }

    func record(_ error: any Error, _ context: String) {
        Logger(subsystem: "com.carstensingh.margin", category: "library")
            .error("\(context, privacy: .public): \(String(describing: error), privacy: .private)")
    }
}
