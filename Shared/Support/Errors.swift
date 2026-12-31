// Typed errors for each seam and the user-facing message view models map them to.
import Foundation

enum ImportError: Error, Sendable, Equatable {
    case unsupported(String)
    case unreadable
    case duplicate(PaperID)
    case storageFailed
}

enum ExtractionError: Error, Sendable, Equatable {
    case documentUnavailable
    case pageOutOfRange(Int)
    case recognitionFailed(Int)
}

enum PersistenceError: Error, Sendable, Equatable {
    case notFound(UUID)
    case duplicate(UUID)
    case saveFailed
    case containerUnavailable
}

enum AnchorError: Error, Sendable, Equatable {
    case notFound
}

enum CrossrefError: Error, Sendable, Equatable {
    case offline
    case notFound
    case rateLimited(retryAfter: TimeInterval?)
    case invalidDOI
    case decoding
    case server(status: Int)
}

struct UserMessage: Sendable, Equatable {
    var title: String
    var detail: String?
}
