// Import chain handler for PDFs: duplicate check, file copy, DOI, insert, then the Crossref lookup afterwards.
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
        let local = await metadata.fill(draft, document: DocumentHandle(paperID: storageID, fileURL: storedURL), doi: nil)
        let id = try await insert(local)
        if let doi {
            let document = DocumentHandle(paperID: id, fileURL: storedURL)
            Task {
                await lookUp(doi, for: id, inserted: local, document: document)
            }
        }
        return ImportResult(paperID: id, doi: doi)
    }

    private func lookUp(_ doi: String, for id: PaperID, inserted: PaperDraft, document: DocumentHandle) async {
        let filled = await metadata.fill(inserted, document: document, doi: doi)
        guard filled.metadataSource == .crossref else { return }
        do {
            guard let current = try await papers.paper(id), current.doi == doi else { return }
            guard current.metadataSource == .edited else {
                let found = PaperMetadata(
                    title: filled.title,
                    authors: filled.authors,
                    journal: filled.journal,
                    year: filled.year,
                    source: .crossref
                )
                try await papers.update(id, .metadata(found))
                return
            }
            let details = PaperDetailsChange(
                title: current.title == inserted.title ? filled.title : current.title,
                authors: current.authors == inserted.authors ? filled.authors : current.authors,
                journal: current.journal == inserted.journal ? filled.journal : current.journal,
                year: current.year == inserted.year ? filled.year : current.year,
                doi: current.doi
            )
            try await papers.update(id, .details(details))
        } catch {
            Logger(subsystem: "com.carstensingh.margin", category: "import")
                .error("Looked-up details not saved: \(String(describing: error), privacy: .public)")
        }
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
