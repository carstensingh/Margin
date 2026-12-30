// Type-erased wrapper so any reading strategy's view can be held and rendered uniformly.
import SwiftUI

struct AnyReadingView: View {
    private let content: AnyView

    init<Content: View>(_ content: Content) {
        self.content = AnyView(content)
    }

    var body: some View {
        content
    }
}
