// Navigation destination that builds one reader view model per paper and keeps it alive while pushed.
import SwiftUI

struct ReaderDestinationView: View {
    let paperID: PaperID
    let coordinator: ReaderCoordinator
    @State private var model: ReaderViewModel?

    var body: some View {
        Group {
            if let model {
                ReaderView(model: model, scenes: coordinator.scenes(for: model))
            } else {
                AppStyle.page.ignoresSafeArea()
            }
        }
        .task {
            if model == nil {
                model = coordinator.makeViewModel(for: paperID)
            }
        }
    }
}
