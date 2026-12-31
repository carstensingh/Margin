// Removes the temporary copy iOS leaves in Documents/Inbox once a shared file is imported or cancelled.
import Foundation
import OSLog

struct ImportInbox: Sendable {
    let directory: URL

    init(directory: URL = ImportInbox.defaultDirectory) {
        self.directory = directory
    }

    static var defaultDirectory: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent("Inbox", isDirectory: true)
    }

    func contains(_ url: URL) -> Bool {
        let folder = directory.standardizedFileURL.resolvingSymlinksInPath().path
        let parent = url.standardizedFileURL.resolvingSymlinksInPath().deletingLastPathComponent().path
        return parent == folder
    }

    func discard(_ url: URL) {
        guard contains(url), FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            Logger(subsystem: "com.carstensingh.margin", category: "import")
                .error("Inbox copy not removed: \(error.localizedDescription, privacy: .private)")
        }
    }
}
