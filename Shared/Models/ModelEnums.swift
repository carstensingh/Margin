// Stored enumerations shared by the SwiftData models and their snapshots.
import Foundation

enum ReadingMode: String, Codable, Sendable, CaseIterable {
    case reflowed
    case column
}

enum FileType: String, Codable, Sendable {
    case pdf
}

enum MetadataSource: String, Codable, Sendable {
    case crossref
    case pdfAttributes
    case fileName
    case edited
}
