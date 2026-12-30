// Tells whether a caption text labels a figure or a table, for the reading views.
import Foundation

enum CaptionLabel {
    static func kind(of text: String) -> ReferenceKind? {
        BlockClassifier(sizesAreExact: true).captionLabel(text)
    }
}
