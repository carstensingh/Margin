// Figure and table reference seam: mention values and the locator chain result with page fallback.
import CoreGraphics
import Foundation

enum ReferenceKind: String, Sendable, Codable {
    case figure
    case table
}

struct ReferenceMention: Sendable, Hashable {
    var kind: ReferenceKind
    var label: String
    var pageIndex: Int
}

enum ReferenceLocation: Sendable, Equatable {
    case found(kind: ReferenceKind, pageIndex: Int, bounds: CGRect)
    case unknown(pageIndex: Int)
}

protocol ReferenceLocating: Sendable {
    func locate(_ mention: ReferenceMention, in document: DocumentHandle) async -> ReferenceLocation
}
