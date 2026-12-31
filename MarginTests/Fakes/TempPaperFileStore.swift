// Fake paper file store that keeps files in a unique temporary folder.
import Foundation
@testable import Margin

struct TempPaperFileStore: PaperFileStoring {
    let store: PaperFileStore

    init() {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("papers-\(UUID().uuidString)", isDirectory: true)
        store = PaperFileStore(directory: folder)
    }

    var directory: URL {
        store.directory
    }

    var storedEntries: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
    }

    func store(_ source: URL, as id: PaperID) throws -> String {
        try store.store(source, as: id)
    }

    func url(for fileName: String) -> URL {
        store.url(for: fileName)
    }

    func delete(fileName: String) throws {
        try store.delete(fileName: fileName)
    }

    func byteCount(of fileName: String) -> Int64? {
        store.byteCount(of: fileName)
    }
}
