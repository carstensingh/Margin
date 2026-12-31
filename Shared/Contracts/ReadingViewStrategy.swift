// Strategy seam for the reflowed and column reading views and the factory that creates them.
import Foundation

struct ReadingEvents: Sendable {
    var onReferenceMention: @Sendable (ReferenceMention) -> Void
    var onPositionChange: @Sendable (ReadingPosition) -> Void
    var onModeRequest: @Sendable (ReadingPosition) -> Void = { _ in }
}

@MainActor
protocol ReadingViewStrategy: AnyObject {
    var mode: ReadingMode { get }
    func makeView(paper: PaperHandle, position: ReadingPosition, events: ReadingEvents) -> AnyReadingView
    func scroll(to position: ReadingPosition)
}

protocol ReadingViewStrategyFactory: Sendable {
    @MainActor func make(_ mode: ReadingMode) -> any ReadingViewStrategy
}
