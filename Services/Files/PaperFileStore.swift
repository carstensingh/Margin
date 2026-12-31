// Facade over FileManager that keeps each imported paper file in its own Documents/Papers folder.
import Foundation
import OSLog

struct PaperFileStore: PaperFileStoring {
    let directory: URL

    init(directory: URL = PaperFileStore.defaultDirectory) {
        self.directory = directory
    }

    static var defaultDirectory: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent("Papers", isDirectory: true)
    }

    func store(_ source: URL, as id: PaperID) throws -> String {
        let folder = id.rawValue.uuidString
        let fileName = "\(folder)/\(source.lastPathComponent)"
        do {
            try FileManager.default.createDirectory(
                at: directory.appendingPathComponent(folder, isDirectory: true),
                withIntermediateDirectories: true
            )
            try FileManager.default.copyItem(at: source, to: url(for: fileName))
        } catch {
            log(error, "Paper file not stored")
            throw ImportError.storageFailed
        }
        return fileName
    }

    func url(for fileName: String) -> URL {
        directory.appendingPathComponent(fileName, isDirectory: false)
    }

    func delete(fileName: String) throws {
        let file = url(for: fileName)
        let folder = file.deletingLastPathComponent()
        let target = folder.standardizedFileURL == directory.standardizedFileURL ? file : folder
        guard FileManager.default.fileExists(atPath: target.path) else { return }
        do {
            try FileManager.default.removeItem(at: target)
        } catch {
            log(error, "Paper file not removed")
            throw ImportError.storageFailed
        }
    }

    func byteCount(of fileName: String) -> Int64? {
        do {
            return try url(for: fileName).resourceValues(forKeys: [.fileSizeKey]).fileSize.map(Int64.init)
        } catch {
            log(error, "Paper file size not read")
            return nil
        }
    }

    private func log(_ error: any Error, _ context: String) {
        Logger(subsystem: "com.carstensingh.margin", category: "files")
            .error("\(context, privacy: .public): \(String(describing: error), privacy: .private)")
    }
}
