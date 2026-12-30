// Facade that lists the bundled fixture PDFs and copies imported PDFs into a ReaderLab folder.
import CryptoKit
import Foundation
import PDFKit

struct LabDocumentLibrary: Sendable {
    let fixturesFolder: URL?
    let importsFolder: URL

    static func standard() -> LabDocumentLibrary {
        LabDocumentLibrary(
            fixturesFolder: Bundle.main.resourceURL?.appendingPathComponent("PDFs", isDirectory: true),
            importsFolder: FileManager.default.temporaryDirectory.appendingPathComponent("ReaderLabImports", isDirectory: true)
        )
    }

    func bundledDocuments() throws -> [LabDocument] {
        guard let fixturesFolder, FileManager.default.fileExists(atPath: fixturesFolder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: fixturesFolder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension.lowercased() == "pdf" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap(document(at:))
    }

    func importDocument(from source: URL) throws -> LabDocument {
        let scoped = source.startAccessingSecurityScopedResource()
        defer {
            if scoped {
                source.stopAccessingSecurityScopedResource()
            }
        }
        let folder = importsFolder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent(source.lastPathComponent)
        try FileManager.default.copyItem(at: source, to: destination)
        guard let document = try document(at: destination) else {
            throw ImportError.unreadable
        }
        return document
    }

    private func document(at url: URL) throws -> LabDocument? {
        guard let pdf = PDFDocument(url: url), pdf.pageCount > 0 else { return nil }
        return LabDocument(
            id: try stableID(for: url),
            name: url.deletingPathExtension().lastPathComponent,
            url: url,
            pageCount: pdf.pageCount
        )
    }

    private func stableID(for url: URL) throws -> PaperID {
        let contentHash = try DocumentContentHasher().hash(of: url)
        let digest = Array(SHA256.hash(data: Data("\(url.lastPathComponent)\n\(contentHash)".utf8)))
        let bytes: uuid_t = (
            digest[0], digest[1], digest[2], digest[3], digest[4], digest[5], digest[6], digest[7],
            digest[8], digest[9], digest[10], digest[11], digest[12], digest[13], digest[14], digest[15]
        )
        return PaperID(UUID(uuid: bytes))
    }
}
