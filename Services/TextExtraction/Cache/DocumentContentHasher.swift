// Computes the SHA-256 content hash of a document file by streaming it in chunks.
import CryptoKit
import Foundation

struct DocumentContentHasher: Sendable {
    private let chunkSize = 1 << 20

    func hash(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: chunkSize), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        try handle.close()
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
