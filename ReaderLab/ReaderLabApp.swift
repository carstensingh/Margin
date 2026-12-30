// ReaderLab entry point; builds the composition root and shows the one-screen comparison view.
import SwiftUI

@main
struct ReaderLabApp: App {
    @State private var model = ReaderLabContainer().makeViewModel()

    var body: some Scene {
        WindowGroup {
            ReaderLabView(model: model)
        }
    }
}
