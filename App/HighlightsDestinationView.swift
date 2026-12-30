// Navigation destination that builds one highlights list view model per paper and keeps it alive while pushed.
import SwiftUI

struct HighlightsDestinationView: View {
    let paperID: PaperID
    let coordinator: HighlightsCoordinator
    @State private var model: HighlightsViewModel?

    var body: some View {
        Group {
            if let model {
                HighlightsListView(model: model)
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
