// Root view: the library navigation stack with reader and highlights destinations, or the store failure screen.
import SwiftUI

struct RootView: View {
    @Bindable var coordinator: AppCoordinator

    var body: some View {
        switch coordinator.root {
        case .library:
            NavigationStack(path: $coordinator.path) {
                if let library = coordinator.library {
                    LibraryRootView(coordinator: library)
                        .navigationDestination(for: AppRoute.self) { route in
                            destination(for: route)
                        }
                } else {
                    AppStyle.page.ignoresSafeArea()
                }
            }
        case .storeFailure:
            StoreFailureView(retry: coordinator.retryStore)
        }
    }

    @ViewBuilder private func destination(for route: AppRoute) -> some View {
        switch route {
        case .reader(let paperID):
            if let reader = coordinator.reader {
                ReaderDestinationView(paperID: paperID, coordinator: reader)
            } else {
                AppStyle.page.ignoresSafeArea()
            }
        case .highlights(let paperID):
            if let highlightsList = coordinator.highlightsList {
                HighlightsDestinationView(paperID: paperID, coordinator: highlightsList)
            } else {
                AppStyle.page.ignoresSafeArea()
            }
        }
    }
}
