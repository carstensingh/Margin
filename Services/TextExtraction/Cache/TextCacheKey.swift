// Key locating one cached page of text by paper, content hash, extractor version and page index.
import Foundation

struct TextCacheKey: Sendable, Hashable {
    var paperID: PaperID
    var contentHash: String
    var extractorVersion: Int
    var pageIndex: Int
}
