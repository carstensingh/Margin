// Observable reading preferences shared by the reader chrome and the reading views.
import CoreGraphics
import Observation

@MainActor
@Observable
final class ReadingAppearance {
    nonisolated static let baseSize = 18

    var textSize = ReadingAppearance.baseSize
    var face = ReadingFace.charter

    var textScale: CGFloat {
        CGFloat(textSize) / CGFloat(ReadingAppearance.baseSize)
    }
}

struct ReadingFace: Equatable, Sendable {
    var regular: String?
    var bold: String?

    static let charter = ReadingFace(regular: "Charter-Roman", bold: "Charter-Bold")
}
