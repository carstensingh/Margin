// Facade over FileManager that keeps extracted page text as JSON files in a TextCache folder.
import Foundation

struct TextCacheFileStore: Sendable {
    let root: URL

    init(root: URL) {
        self.root = root
    }

    static func inCachesDirectory() -> TextCacheFileStore {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return TextCacheFileStore(root: caches.appendingPathComponent("TextCache", isDirectory: true))
    }

    func page(for key: TextCacheKey) throws -> PageText? {
        let url = fileURL(for: key)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try JSONDecoder().decode(PageText.self, from: Data(contentsOf: url))
    }

    func save(_ page: PageText, for key: TextCacheKey) throws {
        let url = fileURL(for: key)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(page).write(to: url, options: .atomic)
    }

    func remove(_ key: TextCacheKey) throws {
        let url = fileURL(for: key)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    func removeStaleContent(for paperID: PaperID, keeping contentHash: String, extractorVersion: Int) throws {
        let folder = paperFolder(for: paperID)
        try removeEntries(in: folder, except: contentHash)
        try removeEntries(in: folder.appendingPathComponent(contentHash, isDirectory: true), except: versionFolderName(extractorVersion))
    }

    func removeAll() throws {
        guard FileManager.default.fileExists(atPath: root.path) else { return }
        try FileManager.default.removeItem(at: root)
    }

    func removeAll(for paperID: PaperID) throws {
        let folder = paperFolder(for: paperID)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.removeItem(at: folder)
    }

    func contentHashes(for paperID: PaperID) throws -> [String] {
        let folder = paperFolder(for: paperID)
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    func extractorVersions(for paperID: PaperID, contentHash: String) throws -> [String] {
        let folder = paperFolder(for: paperID).appendingPathComponent(contentHash, isDirectory: true)
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    private func removeEntries(in folder: URL, except kept: String) throws {
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        let entries = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        for entry in entries where entry.lastPathComponent != kept {
            try FileManager.default.removeItem(at: entry)
        }
    }

    private func versionFolderName(_ version: Int) -> String {
        "v\(version)"
    }

    private func paperFolder(for paperID: PaperID) -> URL {
        root.appendingPathComponent(paperID.rawValue.uuidString, isDirectory: true)
    }

    func fileURL(for key: TextCacheKey) -> URL {
        paperFolder(for: key.paperID)
            .appendingPathComponent(key.contentHash, isDirectory: true)
            .appendingPathComponent(versionFolderName(key.extractorVersion), isDirectory: true)
            .appendingPathComponent("\(key.pageIndex).json")
    }
}
