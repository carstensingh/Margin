// Preloads the bundled fixture PDFs into the library when the app is launched for UI tests.
import Foundation
import OSLog

enum UITestSeed {
    static func preload(into repositories: RepositorySet) async {
        let urls = (Bundle.main.urls(forResourcesWithExtension: "pdf", subdirectory: "PDFs") ?? [])
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        let importer = FileImportService.live(
            papers: repositories.papers,
            fileStore: PaperFileStore(),
            inspector: PDFFileInspector(),
            inbox: ImportInbox()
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
