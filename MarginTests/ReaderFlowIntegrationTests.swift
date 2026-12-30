// Runs the real composition: import a fixture PDF, route to the reader, open it, switch modes, leave.
import Foundation
import Testing
@testable import Margin

struct ReaderFlowIntegrationTests {
    @Test @MainActor func importOpenSwitchModesAndReturnToLibrary() async throws {
        let container = AppContainer()
        let coordinator = AppCoordinator(container: container)
        guard case .library(let repositories) = coordinator.root, let reader = coordinator.reader else {
            Issue.record("expected the library state with a reader coordinator")
            return
        }
        let bundle = try #require(Bundle(identifier: "com.carstensingh.margin.tests"))
        let pdf = try #require(bundle.url(forResource: "01-two-column-ecology", withExtension: "pdf", subdirectory: "PDFs"))
        let importer = FileImportService.live(
            papers: repositories.papers,
            fileStore: PaperFileStore(directory: container.locations.papersDirectory),
            inspector: PDFFileInspector(),
            inbox: ImportInbox(directory: container.locations.inboxDirectory)
        )
        let paperID = try await importer.importFile(at: pdf, to: [])
        #expect(try await repositories.papers.paper(paperID) != nil)

        coordinator.showReader(paperID)
        #expect(coordinator.path.count == 1)

        let model = reader.makeViewModel(for: paperID)
        await model.open()
        #expect(model.failure == nil)
        #expect(model.readingView != nil)
        let initial = model.mode

        model.switchMode(to: .column)
        #expect(model.mode == .column)
        #expect(model.readingView != nil)
        model.switchMode(to: .reflowed)
        #expect(model.mode == .reflowed)
        model.switchMode(to: initial)

        model.leave()
        #expect(coordinator.path.isEmpty)
    }
}
