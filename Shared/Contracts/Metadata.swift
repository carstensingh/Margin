// Metadata seams: DOI finder chain, Crossref lookup, source chain, and the Crossref record shape.
import Foundation

struct PaperMetadata: Sendable, Equatable {
    var title: String?
    var authors: [String]
    var journal: String?
    var year: Int?
    var source: MetadataSource
}

struct CrossrefAuthor: Sendable, Equatable, Decodable {
    var given: String?
    var family: String?
    var name: String?
}

struct CrossrefDate: Sendable, Equatable, Decodable {
    var dateParts: [[Int?]]?

    enum CodingKeys: String, CodingKey {
        case dateParts = "date-parts"
    }
}

struct CrossrefWork: Sendable, Equatable, Decodable {
    var title: [String]?
    var author: [CrossrefAuthor]?
    var containerTitle: [String]?
    var issued: CrossrefDate?

    enum CodingKeys: String, CodingKey {
        case title
        case author
        case containerTitle = "container-title"
        case issued
    }
}

struct OpenedDocument: Sendable, Equatable {
    var handle: DocumentHandle
    var title: String?
    var authors: [String]
}

protocol DOIFinding: Sendable {
    func findDOI(in document: DocumentHandle) async -> String?
}

protocol DOIFinderHandler: DOIFinding {
    var next: (any DOIFinderHandler)? { get }
}

protocol MetadataLookup: Sendable {
    func lookup(doi: String) async throws -> PaperMetadata
}

protocol MetadataSourceHandler: Sendable {
    var next: (any MetadataSourceHandler)? { get }
    func fill(_ draft: PaperDraft, document: OpenedDocument, doi: String?) async -> PaperDraft
}

protocol CrossrefRecordAdapting: Sendable {
    func metadata(from record: CrossrefWork) -> PaperMetadata
}
