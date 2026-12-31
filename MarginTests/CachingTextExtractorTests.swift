// Tests for the caching proxy: cache hits, persistence across instances, content hash invalidation and failures.
import Foundation
import Testing
@testable import Margin

@Suite final class CachingTextExtractorTests {
    private let folder: URL
    private let store: TextCacheFileStore
    private let document: DocumentHandle

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        store = TextCacheFileStore(root: folder.appendingPathComponent("TextCache", isDirectory: true))
        let fileURL = folder.appendingPathComponent("paper.pdf")
        try Data("first version".utf8).write(to: fileURL)
        document = DocumentHandle(paperID: PaperID(), fileURL: fileURL)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    @Test func secondCallIsServedFromTheCache() async throws {
        let fake = CountingTextExtractor()
        let proxy = CachingTextExtractor(wrapping: fake, store: store)

        let first = try await proxy.extract(page: 2, of: document)
        let second = try await proxy.extract(page: 2, of: document)

        #expect(first == second)
        #expect(await fake.requestedPages == [2])
    }

    @Test func pagesAreCachedSeparately() async throws {
        let fake = CountingTextExtractor()
        let proxy = CachingTextExtractor(wrapping: fake, store: store)

        let zero = try await proxy.extract(page: 0, of: document)
        let one = try await proxy.extract(page: 1, of: document)
        let zeroAgain = try await proxy.extract(page: 0, of: document)

        #expect(zero.pageIndex == 0)
        #expect(one.pageIndex == 1)
        #expect(zeroAgain == zero)
        #expect(await fake.requestedPages == [0, 1])
    }

    @Test func cacheSurvivesANewProxyInstance() async throws {
        let firstFake = CountingTextExtractor(source: .vision)
        let first = try await CachingTextExtractor(wrapping: firstFake, store: store).extract(page: 0, of: document)

        let secondFake = CountingTextExtractor()
        let second = try await CachingTextExtractor(wrapping: secondFake, store: store).extract(page: 0, of: document)

        #expect(second == first)
        #expect(second.source == .vision)
        #expect(await secondFake.requestedPages.isEmpty)
    }

    @Test func changedContentInvalidatesTheCache() async throws {
        let fake = CountingTextExtractor()
        let proxy = CachingTextExtractor(wrapping: fake, store: store)

        let before = try await proxy.extract(page: 0, of: document)
        let hashesBefore = try store.contentHashes(for: document.paperID)
        try Data("second version, with different bytes".utf8).write(to: document.fileURL)
        let after = try await proxy.extract(page: 0, of: document)
        let hashesAfter = try store.contentHashes(for: document.paperID)

        #expect(before != after)
        #expect(await fake.requestedPages == [0, 0])
        #expect(hashesBefore.count == 1)
        #expect(hashesAfter.count == 1)
        #expect(hashesBefore != hashesAfter)
    }

    @Test func changedContentInvalidatesAcrossProxyInstances() async throws {
        _ = try await CachingTextExtractor(wrapping: CountingTextExtractor(), store: store).extract(page: 0, of: document)
        try Data("second version, with different bytes".utf8).write(to: document.fileURL)

        let fake = CountingTextExtractor()
        _ = try await CachingTextExtractor(wrapping: fake, store: store).extract(page: 0, of: document)

        #expect(await fake.requestedPages == [0])
    }

    @Test func sameContentUnderAnotherPaperIsNotShared() async throws {
        let fake = CountingTextExtractor()
        let proxy = CachingTextExtractor(wrapping: fake, store: store)
        let other = DocumentHandle(paperID: PaperID(), fileURL: document.fileURL)

        _ = try await proxy.extract(page: 0, of: document)
        _ = try await proxy.extract(page: 0, of: other)

        #expect(await fake.requestedPages == [0, 0])
    }

    @Test func failuresAreNotCached() async throws {
        let fake = CountingTextExtractor(failure: .recognitionFailed(0))
        let proxy = CachingTextExtractor(wrapping: fake, store: store)

        await #expect(throws: ExtractionError.recognitionFailed(0)) {
            try await proxy.extract(page: 0, of: self.document)
        }
        await fake.stopFailing()
        let page = try await proxy.extract(page: 0, of: document)

        #expect(page.pageIndex == 0)
        #expect(await fake.requestedPages == [0, 0])
    }

    @Test func unreadableCacheFileFallsBackToTheExtractor() async throws {
        let fake = CountingTextExtractor()
        let proxy = CachingTextExtractor(wrapping: fake, store: store)
        _ = try await proxy.extract(page: 0, of: document)
        let contentHash = try #require(try store.contentHashes(for: document.paperID).first)
        let key = TextCacheKey(paperID: document.paperID, contentHash: contentHash, extractorVersion: TextExtractionVersion.current, pageIndex: 0)
        #expect(FileManager.default.fileExists(atPath: store.fileURL(for: key).path))
        try Data("not json".utf8).write(to: store.fileURL(for: key))

        let page = try await proxy.extract(page: 0, of: document)

        #expect(await fake.requestedPages == [0, 0])
        #expect(try store.page(for: key) == page)
    }

    @Test func missingDocumentThrowsDocumentUnavailable() async throws {
        let fake = CountingTextExtractor()
        let proxy = CachingTextExtractor(wrapping: fake, store: store)
        let missing = DocumentHandle(paperID: PaperID(), fileURL: folder.appendingPathComponent("missing.pdf"))

        await #expect(throws: ExtractionError.documentUnavailable) {
            try await proxy.extract(page: 0, of: missing)
        }
        #expect(await fake.requestedPages.isEmpty)
    }

    @Test func concurrentRequestsForOnePageShareOneExtraction() async throws {
        let fake = CountingTextExtractor()
        let proxy = CachingTextExtractor(wrapping: fake, store: store)
        let document = document

        async let first = proxy.extract(page: 3, of: document)
        async let second = proxy.extract(page: 3, of: document)
        let pages = try await [first, second]

        #expect(pages[0] == pages[1])
        #expect(await fake.requestedPages == [3])
    }

    @Test func removeAllEmptiesTheCache() async throws {
        let fake = CountingTextExtractor()
        let proxy = CachingTextExtractor(wrapping: fake, store: store)

        _ = try await proxy.extract(page: 0, of: document)
        try await proxy.removeAll()
        _ = try await proxy.extract(page: 0, of: document)

        #expect(await fake.requestedPages == [0, 0])
    }

    @Test func aNewExtractorVersionIgnoresOlderEntries() async throws {
        let oldFake = CountingTextExtractor(source: .vision)
        let old = try await CachingTextExtractor(wrapping: oldFake, store: store, extractorVersion: 1).extract(page: 0, of: document)

        let newFake = CountingTextExtractor()
        let proxy = CachingTextExtractor(wrapping: newFake, store: store, extractorVersion: 2)
        let fresh = try await proxy.extract(page: 0, of: document)
        let again = try await proxy.extract(page: 0, of: document)

        #expect(fresh != old)
        #expect(fresh.source == .pdfKit)
        #expect(again == fresh)
        #expect(await newFake.requestedPages == [0])
    }

    @Test func aNewExtractorVersionRemovesOlderEntries() async throws {
        _ = try await CachingTextExtractor(wrapping: CountingTextExtractor(), store: store, extractorVersion: 1).extract(page: 0, of: document)
        let contentHash = try #require(try store.contentHashes(for: document.paperID).first)
        let before = try store.extractorVersions(for: document.paperID, contentHash: contentHash)

        _ = try await CachingTextExtractor(wrapping: CountingTextExtractor(), store: store, extractorVersion: 2).extract(page: 0, of: document)
        let after = try store.extractorVersions(for: document.paperID, contentHash: contentHash)
        let oldKey = TextCacheKey(paperID: document.paperID, contentHash: contentHash, extractorVersion: 1, pageIndex: 0)

        #expect(before == ["v1"])
        #expect(after == ["v2"])
        #expect(try store.page(for: oldKey) == nil)
        #expect(try store.contentHashes(for: document.paperID) == [contentHash])
    }

    @Test func theSameExtractorVersionStillHitsTheCacheAcrossInstances() async throws {
        _ = try await CachingTextExtractor(wrapping: CountingTextExtractor(), store: store, extractorVersion: 7).extract(page: 0, of: document)

        let fake = CountingTextExtractor()
        _ = try await CachingTextExtractor(wrapping: fake, store: store, extractorVersion: 7).extract(page: 0, of: document)

        #expect(await fake.requestedPages.isEmpty)
    }

    @Test func keysDifferByExtractorVersion() {
        let paper = PaperID()
        let one = TextCacheKey(paperID: paper, contentHash: "abc", extractorVersion: 1, pageIndex: 0)
        let two = TextCacheKey(paperID: paper, contentHash: "abc", extractorVersion: 2, pageIndex: 0)

        #expect(one != two)
    }

    @Test func anAnchorStillResolvesAfterAnExtractorVersionBumpReExtractsThePage() async throws {
        let bundle = try #require(Bundle(identifier: "com.carstensingh.margin.tests"))
        let url = try #require(bundle.url(forResource: "01-two-column-ecology", withExtension: "pdf", subdirectory: "PDFs"))
        let paper = DocumentHandle(paperID: PaperID(), fileURL: url)
        let service = TextAnchorService()
        let old = try await CachingTextExtractor(wrapping: TextExtractionChain.make(), store: store, extractorVersion: TextExtractionVersion.current)
            .extract(page: 6, of: paper)
        let prose = TextAnchorService.readable(old).filter { $0.kind == .paragraph && $0.text.split(separator: " ").count >= 30 }
        let block = try #require(prose.isEmpty ? nil : prose[prose.count / 2])
        let quote = block.text.split(separator: " ")[8..<20].joined(separator: " ")
        let anchor = service.anchor(in: block.text, selected: try #require(block.text.range(of: quote)), pageIndex: 6)
        let hash = try #require(try store.contentHashes(for: paper.paperID).first)
        #expect(try store.extractorVersions(for: paper.paperID, contentHash: hash) == ["v\(TextExtractionVersion.current)"])

        let counter = CountingChain()
        let bumped = try await CachingTextExtractor(wrapping: counter, store: store, extractorVersion: TextExtractionVersion.current + 1)
            .extract(page: 6, of: paper)
        #expect(await counter.pages == [6])
        #expect(try store.extractorVersions(for: paper.paperID, contentHash: hash) == ["v\(TextExtractionVersion.current + 1)"])
        guard case .exact = service.resolve(anchor, in: bumped) else {
            Issue.record("Anchor did not resolve exactly after the version bump")
            return
        }
    }
}

private actor CountingChain: TextExtracting {
    private(set) var pages: [Int] = []
    private let chain = TextExtractionChain.make()

    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        pages.append(page)
        return try await chain.extract(page: page, of: document)
    }
}

extension TextCacheFileStore {
    func contentHashes(for paperID: PaperID) throws -> [String] {
        try entries(in: root.appendingPathComponent(paperID.rawValue.uuidString, isDirectory: true))
    }

    func extractorVersions(for paperID: PaperID, contentHash: String) throws -> [String] {
        let paper = root.appendingPathComponent(paperID.rawValue.uuidString, isDirectory: true)
        return try entries(in: paper.appendingPathComponent(contentHash, isDirectory: true))
    }

    private func entries(in folder: URL) throws -> [String] {
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }
}
