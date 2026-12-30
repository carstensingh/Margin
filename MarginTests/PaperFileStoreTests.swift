// Tests for the paper file store, the import inbox and the PDF file inspector.
import Foundation
import Testing
@testable import Margin

struct PaperFileStoreTests {
    @Test func storeKeepsTheOriginalNameInItsOwnFolder() throws {
        let store = TempPaperFileStore()
        let source = try SamplePDF.write(named: "ling-kelp-2024.pdf")
        let id = PaperID()

        let fileName = try store.store(source, as: id)

        #expect(fileName == "\(id.rawValue.uuidString)/ling-kelp-2024.pdf")
        #expect(FileManager.default.fileExists(atPath: store.url(for: fileName).path))
        #expect(FileManager.default.fileExists(atPath: source.path))
    }

    @Test func deleteRemovesTheFileAndItsFolder() throws {
        let store = TempPaperFileStore()
        let fileName = try store.store(try SamplePDF.write(), as: PaperID())

        try store.delete(fileName: fileName)

        #expect(store.storedEntries.isEmpty)
        try store.delete(fileName: fileName)
    }

    @Test func storeOfAMissingFileFails() throws {
        let store = TempPaperFileStore()
        let missing = try SamplePDF.folder().appendingPathComponent("missing.pdf")

        #expect(throws: ImportError.storageFailed) {
            try store.store(missing, as: PaperID())
        }
    }

    @Test func inboxDiscardsOnlyItsOwnFiles() throws {
        let inbox = ImportInbox(directory: try SamplePDF.folder())
        let inside = try SamplePDF.write(named: "shared.pdf", in: inbox.directory)
        let outside = try SamplePDF.write(named: "kept.pdf")

        #expect(inbox.contains(inside))
        #expect(!inbox.contains(outside))
        inbox.discard(inside)
        inbox.discard(outside)

        #expect(!FileManager.default.fileExists(atPath: inside.path))
        #expect(FileManager.default.fileExists(atPath: outside.path))
    }

    @Test func inspectorReadsWhatThePDFProvides() throws {
        let url = try SamplePDF.write(named: "kelp.pdf", title: " Kelp collapse ", author: "Scott Ling; Craig Johnson and Ken Ridgway", pages: 3)

        let facts = try PDFFileInspector().facts(at: url)

        #expect(facts.fileName == "kelp.pdf")
        #expect(facts.pageCount == 3)
        #expect(facts.byteCount > 0)
        #expect(!facts.isScanned)
        #expect(facts.title == "Kelp collapse")
        #expect(facts.authors == ["Scott Ling", "Craig Johnson", "Ken Ridgway"])
    }

    @Test func inspectorFlagsAPDFWithoutTextAsScanned() throws {
        let facts = try PDFFileInspector().facts(at: try SamplePDF.write(text: nil))

        #expect(facts.isScanned)
        #expect(facts.title == nil)
        #expect(facts.authors.isEmpty)
    }

    @Test func inspectorRejectsAFileThatIsNotAPDF() throws {
        let url = try SamplePDF.writeGarbage(named: "broken.pdf")

        #expect(throws: ImportError.unreadable) {
            try PDFFileInspector().facts(at: url)
        }
    }

    @Test func textCacheForgetsOnePaper() throws {
        let cache = TextCacheFileStore(root: try SamplePDF.folder())
        let removed = PaperID()
        let kept = PaperID()
        let page = PageText(pageIndex: 0, blocks: [], source: .pdfKit)
        try cache.save(page, for: TextCacheKey(paperID: removed, contentHash: "a", extractorVersion: 1, pageIndex: 0))
        try cache.save(page, for: TextCacheKey(paperID: kept, contentHash: "b", extractorVersion: 1, pageIndex: 0))

        try cache.removeAll(for: removed)
        try cache.removeAll(for: removed)

        #expect(try cache.contentHashes(for: removed).isEmpty)
        #expect(try cache.contentHashes(for: kept) == ["b"])
    }
}
