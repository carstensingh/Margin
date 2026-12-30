// Tests that the ReaderLab report records each failed measurement step as an error.
import Foundation
import Testing
@testable import ReaderLab

@Suite final class LabReportRunnerTests {
    private let folder: URL
    private let runner: LabReportRunner

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = TextCacheFileStore(root: folder.appendingPathComponent("TextCache", isDirectory: true))
        runner = LabReportRunner(
            cache: CachingTextExtractor(wrapping: TextExtractionChain.make(), store: store),
            library: LabDocumentLibrary(fixturesFolder: nil, importsFolder: folder.appendingPathComponent("Imports", isDirectory: true)),
            outputURL: folder.appendingPathComponent("report.json")
        )
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    @Test func everyFailedStepIsRecordedForAMissingDocument() async throws {
        let missing = DocumentHandle(paperID: PaperID(), fileURL: folder.appendingPathComponent("missing.pdf"))

        let page = await runner.measure(page: 0, of: missing)

        #expect(page.errors.map(\.step) == ["textLayer", "pdfKit", "vision", "chainFirst", "chainCached"])
        #expect(page.errors.allSatisfy { !$0.message.isEmpty })
        #expect(page.hasTextLayer == nil)
        #expect(page.pdfKitMilliseconds == nil)
        #expect(page.visionMilliseconds == nil)
        #expect(page.firstMilliseconds == nil)
        #expect(page.cachedMilliseconds == nil)
        #expect(page.chainSource == nil)
    }

    @Test func aPageOutOfRangeIsRecordedNotHidden() async throws {
        let document = try #require(try LabDocumentLibrary.standard().bundledDocuments().first { $0.name.hasPrefix("04") })

        let page = await runner.measure(page: document.pageCount, of: document.documentHandle)

        #expect(page.errors.map(\.step).contains("pdfKit"))
        #expect(page.errors.map(\.step).contains("chainFirst"))
        #expect(page.pdfKitBlocks.isEmpty)
    }

    @Test func aReadablePageHasNoErrors() async throws {
        let document = try #require(try LabDocumentLibrary.standard().bundledDocuments().first { $0.name.hasPrefix("04") })

        let page = await runner.measure(page: 0, of: document.documentHandle)

        #expect(page.errors.isEmpty)
        #expect(page.hasTextLayer == true)
        #expect(page.chainSource == TextSource.pdfKit.rawValue)
        #expect(page.pdfKitMilliseconds != nil)
        #expect(page.visionMilliseconds != nil)
        #expect(page.cachedMilliseconds != nil)
        #expect(!page.pdfKitBlocks.isEmpty)
    }

    @Test func errorsAreWrittenIntoTheReportFile() async throws {
        let missing = DocumentHandle(paperID: PaperID(), fileURL: folder.appendingPathComponent("missing.pdf"))
        let page = await runner.measure(page: 0, of: missing)
        let report = LabReport(documents: [LabDocumentReport(name: "missing", pageCount: 1, pages: [page])], finished: true)

        let decoded = try JSONDecoder().decode(LabReport.self, from: JSONEncoder().encode(report))

        #expect(decoded.documents.first?.pages.first?.errors == page.errors)
        #expect(decoded.documents.first?.pages.first?.errors.count == 5)
    }
}
