// Locates the fixture PDFs bundled with ReaderLab for tests.
import Foundation
@testable import ReaderLab

enum Fixture {
    static func url(_ name: String) -> URL {
        (Bundle.main.resourceURL ?? URL(filePath: "/"))
            .appendingPathComponent("PDFs", isDirectory: true)
            .appendingPathComponent("\(name).pdf")
    }

    static func document(_ name: String) -> DocumentHandle {
        DocumentHandle(paperID: PaperID(), fileURL: url(name))
    }
}
