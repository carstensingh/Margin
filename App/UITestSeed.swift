// Preloads the bundled fixture PDFs into the library when a Debug build is launched for UI tests.
#if DEBUG
import Foundation
import OSLog

enum UITestSeed {
    static func preload(into repositories: RepositorySet, locations: StorageLocations) async {
        let urls = (Bundle.main.urls(forResourcesWithExtension: "pdf", subdirectory: "PDFs") ?? [])
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        let importer = FileImportService.live(
            papers: repositories.papers,
            fileStore: PaperFileStore(directory: locations.papersDirectory),
            inspector: PDFFileInspector(),
            inbox: ImportInbox(directory: locations.inboxDirectory)
        )
        for url in urls {
            do {
                _ = try await importer.importFile(at: url, to: [])
            } catch {
                Logger(subsystem: "com.carstensingh.margin", category: "uitest")
                    .error("Fixture \(url.lastPathComponent, privacy: .public) not imported: \(error, privacy: .public)")
            }
        }
    }
}
#endif
