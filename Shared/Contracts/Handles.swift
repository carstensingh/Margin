// Small Sendable handles and geometry values that cross actor boundaries instead of PDFKit objects.
import CoreGraphics
import Foundation

struct PaperHandle: Sendable, Hashable {
    var id: PaperID
    var fileURL: URL
    var pageCount: Int
}

struct DocumentHandle: Sendable, Hashable {
    var paperID: PaperID
    var fileURL: URL
}

struct VisibleRegion: Sendable, Equatable {
    var pageIndex: Int
    var rect: CGRect
}

struct PageRect: Sendable, Equatable {
    var pageIndex: Int
    var rect: CGRect
}
