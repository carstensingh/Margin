// File import entry point that runs the import handler chain under security-scoped access.
import Foundation

struct FileImportService: FileImporting {
    private let chain: any ImportHandler
    private let inbox: ImportInbox

    init(chain: any ImportHandler, inbox: ImportInbox) {
        self.chain = chain
        self.inbox = inbox
    }

    static func live(
        papers: any PaperRepository,
        fileStore: any PaperFileStoring,
        inspector: any PDFFileInspecting,
        inbox: ImportInbox,
        doiFinder: any DOIFinding = MetadataChain.doiFinder(),
        lookup: (any MetadataLookup)? = nil
    ) -> FileImportService {
        let metadata = MetadataChain.sources(lookup: lookup, inspector: inspector)
        let chain = PDFImportHandler(
            papers: papers,
            fileStore: fileStore,
            inspector: inspector,
            doiFinder: doiFinder,
            metadata: metadata,
            next: UnsupportedFileHandler()
        )
        return FileImportService(chain: chain, inbox: inbox)
    }

    func importFile(at url: URL, to shelves: [ShelfID]) async throws -> PaperID {
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped { url.stopAccessingSecurityScopedResource() }
            inbox.discard(url)
        }
        return try await chain.handle(ImportRequest(sourceURL: url, shelfIDs: shelves)).paperID
    }
}
