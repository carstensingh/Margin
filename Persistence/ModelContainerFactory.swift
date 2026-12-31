// Creates the SwiftData container for the four Margin models, on disk or in memory.
import Foundation
import OSLog
import SwiftData

enum ModelContainerFactory {
    static var schema: Schema {
        Schema([Paper.self, Shelf.self, Highlight.self, Bookmark.self])
    }

    static func make(inMemory: Bool = false) throws(PersistenceError) -> ModelContainer {
        let schema = schema
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            Logger(subsystem: "com.carstensingh.margin", category: "persistence")
                .fault("Model container failed to open: \(error, privacy: .private)")
            throw .containerUnavailable
        }
    }
}
