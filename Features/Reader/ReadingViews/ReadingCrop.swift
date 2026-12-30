// A tapped figure, table or equation crop, carried from a reading view to the reader.
import CoreGraphics
import Foundation

struct ReadingCrop: Sendable, Equatable {
    var kind: BlockKind
    var pageIndex: Int
    var bounds: CGRect
    var caption: String?
    var text: String
}
