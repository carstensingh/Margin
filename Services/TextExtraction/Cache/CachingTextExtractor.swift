// Proxy that serves cached page text from the TextCache store before asking the wrapped extractor.
import Foundation
import OSLog

actor CachingTextExtractor: TextExtracting {
    private struct DocumentStamp: Equatable {
        var size: UInt64
        var modified: Date
    }

    private struct KnownDocument {
        var stamp: DocumentStamp
        var contentHash: String
    }

    private let wrapped: any TextExtracting
    private let store: TextCacheFileStore
    private let extractorVersion: Int
    private let hasher = DocumentContentHasher()
    private let logger = Logger(subsystem: "com.carstensingh.margin", category: "TextCache")
    private var knownDocuments: [URL: KnownDocument] = [:]
    private var inFlight: [TextCacheKey: Task<PageText, any Error>] = [:]

    init(
        wrapping wrapped: any TextExtracting,
        store: TextCacheFileStore,
        extractorVersion: Int = TextExtractionVersion.current
    ) {
        self.wrapped = wrapped
        self.store = store
        self.extractorVersion = extractorVersion
    }

    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        let key = TextCacheKey(
            paperID: document.paperID,
            contentHash: try contentHash(of: document),
            extractorVersion: extractorVersion,
            pageIndex: page
        )
        if let running = inFlight[key] {
            return try await running.value
        }
        if let cached = cachedPage(for: key) {
            return cached
        }
        let wrapped = wrapped
        let task = Task { try await wrapped.extract(page: page, of: document) }
        inFlight[key] = task
        defer { inFlight[key] = nil }
        let fresh = try await task.value
        do {
            try store.save(fresh, for: key)
        } catch {
            logger.error("Saving page \(page) to the text cache failed: \(error)")
        }
        return fresh
    }

    func removeAll() throws {
        knownDocuments.removeAll()
        try store.removeAll()
    }

    private func cachedPage(for key: TextCacheKey) -> PageText? {
        do {
            return try store.page(for: key)
        } catch {
            logger.error("Reading page \(key.pageIndex) from the text cache failed: \(error)")
            discard(key)
            return nil
        }
    }

    private func discard(_ key: TextCacheKey) {
        do {
            try store.remove(key)
        } catch {
            logger.error("Removing unreadable page \(key.pageIndex) from the text cache failed: \(error)")
        }
    }

    private func contentHash(of document: DocumentHandle) throws -> String {
        let url = document.fileURL
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            let stamp = DocumentStamp(
                size: (attributes[.size] as? NSNumber)?.uint64Value ?? 0,
                modified: attributes[.modificationDate] as? Date ?? .distantPast
            )
            if let known = knownDocuments[url], known.stamp == stamp {
                return known.contentHash
            }
            let contentHash = try hasher.hash(of: url)
            knownDocuments[url] = KnownDocument(stamp: stamp, contentHash: contentHash)
            removeStaleContent(for: document.paperID, keeping: contentHash)
            return contentHash
        } catch {
            logger.error("Hashing a document for the text cache failed: \(error)")
            throw ExtractionError.documentUnavailable
        }
    }

    private func removeStaleContent(for paperID: PaperID, keeping contentHash: String) {
        do {
            try store.removeStaleContent(for: paperID, keeping: contentHash, extractorVersion: extractorVersion)
        } catch {
            logger.error("Removing stale text cache entries failed: \(error)")
        }
    }
}
