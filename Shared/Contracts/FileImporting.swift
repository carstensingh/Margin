// File import seam with the request and result values the import handler chain passes along.
import Foundation

struct ImportRequest: Sendable, Equatable {
    var sourceURL: URL
    var shelfIDs: [ShelfID]
}

struct ImportResult: Sendable, Equatable {
    var paperID: PaperID
}

protocol FileImporting: Sendable {
    func importFile(at url: URL, to shelves: [ShelfID]) async throws -> PaperID
}

protocol ImportHandler: Sendable {
    var next: (any ImportHandler)? { get }
    func handle(_ request: ImportRequest) async throws -> ImportResult
}

protocol PaperFileStoring: Sendable {
    func store(_ source: URL, as id: PaperID) throws -> String
    func url(for fileName: String) -> URL
    func delete(fileName: String) throws
    func byteCount(of fileName: String) -> Int64?
}
