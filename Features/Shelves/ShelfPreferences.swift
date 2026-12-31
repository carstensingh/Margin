// Remembers each shelf's filters and sort choice in user defaults.
import Foundation
import OSLog

enum ShelfSort: String, Codable, CaseIterable, Sendable {
    case dateAdded
    case title
    case year

    var title: String {
        switch self {
        case .dateAdded: "Date added"
        case .title: "Title"
        case .year: "Year"
        }
    }
}

struct ShelfViewChoice: Codable, Equatable, Sendable {
    var unreadOnly = false
    var highlightedOnly = false
    var sort = ShelfSort.dateAdded
    var isReversed = false
}

struct ShelfPreferences: Sendable {
    let suiteName: String?

    init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    func choice(for scope: ShelfScope) -> ShelfViewChoice {
        guard let data = defaults.data(forKey: key(for: scope)) else { return ShelfViewChoice() }
        do {
            return try JSONDecoder().decode(ShelfViewChoice.self, from: data)
        } catch {
            record(error)
            return ShelfViewChoice()
        }
    }

    func save(_ choice: ShelfViewChoice, for scope: ShelfScope) {
        do {
            defaults.set(try JSONEncoder().encode(choice), forKey: key(for: scope))
        } catch {
            record(error)
        }
    }

    func forget(_ shelf: ShelfID) {
        defaults.removeObject(forKey: key(for: .shelf(shelf)))
    }

    private func key(for scope: ShelfScope) -> String {
        switch scope {
        case .shelf(let id): "shelf.view.\(id.rawValue.uuidString)"
        case .unshelved: "shelf.view.unshelved"
        }
    }

    private func record(_ error: any Error) {
        Logger(subsystem: "com.carstensingh.margin", category: "shelves")
            .error("Shelf view choice not kept: \(String(describing: error), privacy: .private)")
    }
}
