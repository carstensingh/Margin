// Highlight palette from the design: four colors, each paired with a shape for color-free telling.
import Foundation

enum HighlightShape: String, Codable, Sendable {
    case circle
    case square
    case triangle
    case diamond
}

enum HighlightColor: String, Codable, Sendable, CaseIterable {
    case yellow
    case rose
    case sage
    case sky

    var shape: HighlightShape {
        switch self {
        case .yellow: .circle
        case .rose: .square
        case .sage: .triangle
        case .sky: .diamond
        }
    }
}
