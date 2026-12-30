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

    let locations: StorageLocations
    let lastPositions: any LastPositionStoring
    private let open: @Sendable () -> StoreOutcome
    private var sweep: Task<Void, Never>?

    init(
        locations: StorageLocations = AppContainer.defaultLocations(),
        lastPositions: (any LastPositionStoring)? = nil,
        open: @escaping @Sendable () -> StoreOutcome = AppContainer.openDefaultStore
    ) {
        self.locations = locations
        self.lastPositions = lastPositions ?? DefaultsLastPositionStore(suiteName: locations.defaultsSuiteName)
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
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains(uiTestingArgument)
        #else
        false
        #endif
    }

    nonisolated static var isRunningTests: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCTestConfigurationFilePath"] != nil
            || environment["XCTestBundlePath"] != nil
            || environment["XCTestSessionIdentifier"] != nil
            || NSClassFromString("XCTestCase") != nil
    }

    nonisolated static func defaultLocations() -> StorageLocations {
        #if DEBUG
        isRunningTests || isUITesting ? throwawayLocations : .live
        #else
        .live
        #endif
    }

    #if DEBUG
    nonisolated private static let throwawayLocations = StorageLocations.throwaway()
    #endif

    @Sendable nonisolated static func openDefaultStore() -> StoreOutcome {
        do {
            return .ready(try ModelContainerFactory.make(inMemory: isRunningTests || isUITesting))
        } catch {
            return .failed(error)
        }
    }
}
