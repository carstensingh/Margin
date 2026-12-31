// Reads what an opened PDF provides: size, page count, scanned flag, title and authors.
import Foundation
import OSLog
import PDFKit
import UniformTypeIdentifiers

struct PDFFileFacts: Sendable, Equatable {
    var fileName: String
    var byteCount: Int64
    var pageCount: Int
    var isScanned: Bool
    var title: String?
    var authors: [String]
}

protocol PDFFileInspecting: Sendable {
    func facts(of document: PDFDocument, at url: URL) throws(ImportError) -> PDFFileFacts
}

extension PDFFileInspecting {
    func facts(at url: URL) throws(ImportError) -> PDFFileFacts {
        guard UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) ?? false else {
            throw ImportError.unsupported(url.pathExtension)
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
        guard let document = PDFDocument(url: url) else {
            throw ImportError.unreadable
        }
        return try facts(of: document, at: url)
    }
}

struct PDFFileInspector: PDFFileInspecting {
    private let sampledPages = 3

    func facts(of document: PDFDocument, at url: URL) throws(ImportError) -> PDFFileFacts {
        guard !document.isLocked, document.pageCount > 0 else {
            throw ImportError.unreadable
        }
        let attributes = document.documentAttributes ?? [:]
        return PDFFileFacts(
            fileName: url.lastPathComponent,
            byteCount: byteCount(of: url),
            pageCount: document.pageCount,
            isScanned: isScanned(document),
            title: cleaned(attributes[PDFDocumentAttribute.titleAttribute] as? String),
            authors: authors(from: attributes[PDFDocumentAttribute.authorAttribute] as? String)
        )
    }

    private func byteCount(of url: URL) -> Int64 {
        do {
            return Int64(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
        } catch {
            Logger(subsystem: "com.carstensingh.margin", category: "files")
                .error("File size not read: \(String(describing: error), privacy: .private)")
            return 0
        }
    }

    private func isScanned(_ document: PDFDocument) -> Bool {
        let pages = (0..<min(sampledPages, document.pageCount)).compactMap { document.page(at: $0) }
        return pages.allSatisfy { page in
            (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private func cleaned(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func authors(from value: String?) -> [String] {
        guard let value = cleaned(value) else { return [] }
        let separated = value
            .replacingOccurrences(of: " and ", with: ";")
            .replacingOccurrences(of: " & ", with: ";")
        let separator: Character = separated.contains(";") ? ";" : ","
        return separated
            .split(separator: separator)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
