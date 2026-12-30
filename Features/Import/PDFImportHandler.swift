// Import chain handler for PDFs: duplicate check, file copy, DOI, insert, then details from the chain.
import Foundation
import OSLog
import UniformTypeIdentifiers

struct PDFImportHandler: ImportHandler {
    let next: (any ImportHandler)?
    private let papers: any PaperRepository
    private let fileStore: any PaperFileStoring
    private let inspector: any PDFFileInspecting
    private let doiFinder: any DOIFinding
    private let metadata: any MetadataSourceHandler
    private let hasher = DocumentContentHasher()

    init(
        papers: any PaperRepository,
        fileStore: any PaperFileStoring,
        inspector: any PDFFileInspecting,
        doiFinder: any DOIFinding,
        metadata: any MetadataSourceHandler,
        next: (any ImportHandler)?
    ) {
        self.papers = papers
        self.fileStore = fileStore
        self.inspector = inspector
        self.doiFinder = doiFinder
        self.metadata = metadata
        self.next = next
    }

    static func accepts(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) ?? false
    }

    func handle(_ request: ImportRequest) async throws -> ImportResult {
        let source = request.sourceURL
        guard PDFImportHandler.accepts(source) else {
            guard let next else { throw ImportError.unsupported(source.pathExtension) }
            return try await next.handle(request)
        }
        let facts = try inspector.facts(at: source)
        if let existing = try await duplicate(of: source, byteCount: facts.byteCount) {
            throw ImportError.duplicate(existing)
        }
        let storageID = PaperID()
        let fileName = try fileStore.store(source, as: storageID)
        let storedURL = fileStore.url(for: fileName)
        let doi = await doiFinder.findDOI(in: DocumentHandle(paperID: storageID, fileURL: storedURL))
        let draft = PaperDraft(
            title: source.deletingPathExtension().lastPathComponent,
            authors: [],
            year: nil,
            journal: nil,
            doi: doi,
            metadataSource: .fileName,
            fileName: fileName,
            fileType: .pdf,
            license: nil,
            shelfIDs: request.shelfIDs
        )
        let id = try await insert(draft)
        let document = DocumentHandle(paperID: id, fileURL: storedURL)
        let filled = await metadata.fill(draft, document: document, doi: doi)
        if filled.metadataSource != .fileName {
            let found = PaperMetadata(
                title: filled.title,
                authors: filled.authors,
                journal: filled.journal,
                year: filled.year,
                source: filled.metadataSource
            )
            try await papers.update(id, .metadata(found))
        }
        return ImportResult(paperID: id, doi: filled.doi)
    }

    private func insert(_ draft: PaperDraft) async throws -> PaperID {
        do {
            return try await papers.insert(draft)
        } catch {
            do {
                try fileStore.delete(fileName: draft.fileName)
            } catch let cleanupError {
                Logger(subsystem: "com.carstensingh.margin", category: "import")
                    .error("Stored file not removed: \(String(describing: cleanupError), privacy: .public)")
            }
            throw error
        }
    }

    private func duplicate(of source: URL, byteCount: Int64) async throws -> PaperID? {
        var sourceHash: String?
        for paper in try await papers.all(sortedBy: .dateAdded) {
            let stored = fileStore.url(for: paper.fileName)
            guard size(of: stored) == byteCount else { continue }
            let wanted: String
            if let sourceHash {
                wanted = sourceHash
            } else {
                wanted = try contentHash(of: source)
                sourceHash = wanted
            }
            if try contentHash(of: stored) == wanted {
                return paper.id
            }
        }
        return nil
    }

    private func contentHash(of url: URL) throws -> String {
        do {
            return try hasher.hash(of: url)
        } catch {
            throw ImportError.unreadable
        }
    }

    private func size(of url: URL) -> Int64? {
        let attributes = FileManager.default.fileExists(atPath: url.path)
            ? (try? FileManager.default.attributesOfItem(atPath: url.path))
            : nil
        return (attributes?[.size] as? NSNumber)?.int64Value
    }
}
