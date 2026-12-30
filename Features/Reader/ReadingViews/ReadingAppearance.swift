// Observable reading preferences shared by the reader chrome and the reading views.
import CoreGraphics
import Observation

@MainActor
@Observable
final class ReadingAppearance {
    nonisolated static let baseSize = 18

    var textSize = ReadingAppearance.baseSize

    var textScale: CGFloat {
        CGFloat(textSize) / CGFloat(ReadingAppearance.baseSize)
    }
}
