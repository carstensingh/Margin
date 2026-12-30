// Tests for the composition root: in-memory store under tests and store retry from the coordinator.
import Foundation
import SwiftData
import Synchronization
import Testing
@testable import Margin

struct AppCompositionTests {
    @Test @MainActor func testHostOpensAnInMemoryStore() throws {
        #expect(AppContainer.isRunningTests)
        guard case .ready(let container) = AppContainer().openStore() else {
            Issue.record("store did not open")
            return
        }
        let inMemory = container.configurations.map(\.isStoredInMemoryOnly)
        #expect(inMemory == [true])
    }

    @Test @MainActor func retryMovesFromFailureToLibrary() throws {
        let attempts = Mutex(0)
        let container = AppContainer {
            let attempt = attempts.withLock { $0 += 1; return $0 }
            if attempt == 1 { return .failed(.containerUnavailable) }
            do {
                return .ready(try ModelContainerFactory.make(inMemory: true))
            } catch {
                return .failed(.containerUnavailable)
            }
        }
        let coordinator = AppCoordinator(container: container)
        guard case .storeFailure(let error) = coordinator.root else {
            Issue.record("expected the failure state first")
            return
        }
        #expect(error == .containerUnavailable)
        coordinator.retryStore()
        guard case .library = coordinator.root else {
            Issue.record("expected the library after retry")
            return
        }
        #expect(attempts.withLock { $0 } == 2)
    }
    @Test @MainActor func testHostUsesThrowawayStorage() {
        let locations = AppContainer().locations
        let temporary = FileManager.default.temporaryDirectory.standardizedFileURL.path
        #expect(locations.defaultsSuiteName == "com.carstensingh.margin.uitest")
        #expect(locations.papersDirectory.standardizedFileURL.path.hasPrefix(temporary))
        #expect(locations.inboxDirectory.standardizedFileURL.path.hasPrefix(temporary))
        #expect(locations.textCacheRoot.standardizedFileURL.path.hasPrefix(temporary))
        #expect(StorageLocations.live.defaultsSuiteName == nil)
    }
}

struct AppRoutingTests {
    @Test @MainActor func libraryRouterPushesReaderAndHighlightsAndPops() {
        let coordinator = AppCoordinator(container: AppContainer())
        guard case .library = coordinator.root else {
            Issue.record("expected the library state")
            return
        }
        #expect(coordinator.reader != nil)
        let paper = PaperID()
        coordinator.showReader(paper)
        #expect(coordinator.path.count == 1)
        coordinator.showHighlights(paper)
        #expect(coordinator.path.count == 2)
        coordinator.pop()
        coordinator.pop()
        coordinator.pop()
        #expect(coordinator.path.isEmpty)
    }
}
