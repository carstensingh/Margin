// Tests for the import chain and service: stored PDF, inserted draft, unsupported, unreadable, duplicate.
import Foundation
import Testing
@testable import Margin

@MainActor
struct ImportChainTests {
    @Test func importStoresThePDFAndInsertsTheDraft() async throws {
        let environment = try LibraryTestEnvironment()
        let shelf = try await environment.repositories.shelves.insert(name: "Marine ecology")
        let url = try SamplePDF.write(named: "ling-kelp-2024.pdf")

        let id = try await environment.services.importer.importFile(at: url, to: [shelf])

        let paper = try await environment.paper(id)
        #expect(paper.title == "ling-kelp-2024")
        #expect(paper.metadataSource == .fileName)
        #expect(paper.fileType == .pdf)
        #expect(paper.shelfIDs == [shelf])
        #expect(paper.fileName.hasSuffix("/ling-kelp-2024.pdf"))
        #expect(FileManager.default.fileExists(atPath: environment.fileStore.url(for: paper.fileName).path))
    }

    @Test func importFillsDetailsFromThePDFAttributes() async throws {
        let environment = try LibraryTestEnvironment()
        let url = try SamplePDF.write(named: "scan-0042.pdf", title: "Kelp forest collapse", author: "Scott Ling, Craig Johnson")

        let id = try await environment.services.importer.importFile(at: url, to: [])

        let paper = try await environment.paper(id)
        #expect(paper.title == "Kelp forest collapse")
        #expect(paper.authors == ["Scott Ling", "Craig Johnson"])
        #expect(paper.metadataSource == .pdfAttributes)
    }

    @Test func importOfAnotherFileTypeIsUnsupported() async throws {
        let environment = try LibraryTestEnvironment()
        let url = try SamplePDF.writeGarbage(named: "notes.txt")

        await #expect(throws: ImportError.unsupported("txt")) {
            try await environment.services.importer.importFile(at: url, to: [])
        }
        #expect(try await environment.repositories.papers.all(sortedBy: .dateAdded).isEmpty)
        #expect(environment.fileStore.storedEntries.isEmpty)
    }

    @Test func unsupportedHandlerEndsTheChain() async throws {
        let handler = UnsupportedFileHandler()
        let request = ImportRequest(sourceURL: URL(filePath: "/tmp/paper.epub"), shelfIDs: [])

        #expect(handler.next == nil)
        await #expect(throws: ImportError.unsupported("epub")) {
            try await handler.handle(request)
        }
    }

    @Test func importOfADamagedPDFIsUnreadable() async throws {
        let environment = try LibraryTestEnvironment()
        let url = try SamplePDF.writeGarbage(named: "broken.pdf")

        await #expect(throws: ImportError.unreadable) {
            try await environment.services.importer.importFile(at: url, to: [])
        }
        #expect(environment.fileStore.storedEntries.isEmpty)
    }

    @Test func importOfTheSameContentIsADuplicate() async throws {
        let environment = try LibraryTestEnvironment()
        let first = try SamplePDF.write(named: "first.pdf")
        let copy = try SamplePDF.folder().appendingPathComponent("renamed.pdf")
        try FileManager.default.copyItem(at: first, to: copy)
        let other = try SamplePDF.write(named: "other.pdf", text: "Coral reef methods")

        let id = try await environment.services.importer.importFile(at: first, to: [])

        await #expect(throws: ImportError.duplicate(id)) {
            try await environment.services.importer.importFile(at: copy, to: [])
        }
        _ = try await environment.services.importer.importFile(at: other, to: [])
        #expect(try await environment.repositories.papers.all(sortedBy: .dateAdded).count == 2)
        #expect(environment.fileStore.storedEntries.count == 2)
    }

    @Test func failedInsertRemovesTheStoredFile() async throws {
        let environment = try LibraryTestEnvironment()
        let url = try SamplePDF.write()
        let unknownShelf = ShelfID()

        await #expect(throws: PersistenceError.notFound(unknownShelf.rawValue)) {
            try await environment.services.importer.importFile(at: url, to: [unknownShelf])
        }
        #expect(environment.fileStore.storedEntries.isEmpty)
    }

    @Test func importDiscardsTheInboxCopy() async throws {
        let environment = try LibraryTestEnvironment()
        let shared = try SamplePDF.write(named: "shared.pdf", in: environment.inbox.directory)
        let picked = try SamplePDF.write(named: "picked.pdf", text: "Statistics")

        _ = try await environment.services.importer.importFile(at: shared, to: [])
        _ = try await environment.services.importer.importFile(at: picked, to: [])

        #expect(!FileManager.default.fileExists(atPath: shared.path))
        #expect(FileManager.default.fileExists(atPath: picked.path))
    }
}
