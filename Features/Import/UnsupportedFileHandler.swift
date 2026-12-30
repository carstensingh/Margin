// Last import chain handler, which rejects every file type no earlier handler accepted.
import Foundation

struct UnsupportedFileHandler: ImportHandler {
    let next: (any ImportHandler)? = nil

    func handle(_ request: ImportRequest) async throws -> ImportResult {
        throw ImportError.unsupported(request.sourceURL.pathExtension)
    }
}
