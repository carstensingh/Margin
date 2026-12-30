// Where the app keeps user defaults, paper files, the import inbox and the text cache.
import Foundation

struct StorageLocations: Sendable {
    let defaultsSuiteName: String?
    let papersDirectory: URL
    let inboxDirectory: URL
    let textCacheRoot: URL

    static let live = StorageLocations(
        defaultsSuiteName: nil,
        papersDirectory: PaperFileStore.defaultDirectory,
        inboxDirectory: ImportInbox.defaultDirectory,
        textCacheRoot: TextCacheFileStore.inCachesDirectory().root
    )

    #if DEBUG
    static func throwaway() -> StorageLocations {
        let suite = "com.carstensingh.margin.uitest"
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("MarginUITest", isDirectory: true)
        try? FileManager.default.removeItem(at: root)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return StorageLocations(
            defaultsSuiteName: suite,
            papersDirectory: root.appendingPathComponent("Papers", isDirectory: true),
            inboxDirectory: root.appendingPathComponent("Inbox", isDirectory: true),
            textCacheRoot: root.appendingPathComponent("TextCache", isDirectory: true)
        )
    }
    #endif
}
