// App entry point that builds the composition root and coordinator and shows the root view.
import SwiftUI

@main
struct MarginApp: App {
    @State private var coordinator: AppCoordinator

    init() {
        let container = AppContainer()
        _coordinator = State(initialValue: AppCoordinator(container: container))
    }

    var body: some Scene {
        WindowGroup {
            RootView(coordinator: coordinator)
        }
    }
}
