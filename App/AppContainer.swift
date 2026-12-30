// Composition root: opens the store, owns the app-lifetime position sweeper, and reads launch flags.
import Foundation
import SwiftData

enum StoreOutcome: Sendable {
    case ready(ModelContainer)
    case failed(PersistenceError)
}

@MainActor
final class AppContainer {
    nonisolated static let uiTestingArgument = "-margin-ui-testing"

    let lastPositions: any LastPositionStoring
    private let open: @Sendable () -> StoreOutcome
    private var sweep: Task<Void, Never>?

    init(
        lastPositions: any LastPositionStoring = DefaultsLastPositionStore(),
        open: @escaping @Sendable () -> StoreOutcome = AppContainer.openDefaultStore
    ) {
        self.lastPositions = lastPositions
        self.open = open
    }

    isolated deinit {
        sweep?.cancel()
    }

    func openStore() -> StoreOutcome {
        open()
    }

    func startSweeping(papers: any PaperRepository) {
        sweep?.cancel()
        let sweeper = LastPositionSweeper(papers: papers, lastPositions: lastPositions)
        sweep = Task { await sweeper.run() }
    }

    nonisolated static var isUITesting: Bool {
        ProcessInfo.processInfo.arguments.contains(uiTestingArgument)
    }

    nonisolated static var isRunningTests: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCTestConfigurationFilePath"] != nil
            || environment["XCTestBundlePath"] != nil
            || environment["XCTestSessionIdentifier"] != nil
            || NSClassFromString("XCTestCase") != nil
    }

    @Sendable nonisolated static func openDefaultStore() -> StoreOutcome {
        do {
            return .ready(try ModelContainerFactory.make(inMemory: isRunningTests || isUITesting))
        } catch {
            return .failed(error)
        }
    }
}
