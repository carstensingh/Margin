// Keeps each paper's last reading position in user defaults so it reopens where it was left.
import Foundation
import OSLog

protocol LastPositionStoring: Sendable {
    func position(for paper: PaperID) -> ReadingPosition?
    func save(_ position: ReadingPosition, for paper: PaperID)
    func forget(_ paper: PaperID)
}

struct DefaultsLastPositionStore: LastPositionStoring {
    let suiteName: String?

    init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    private func key(_ paper: PaperID) -> String {
        "reader.lastPosition.\(paper.rawValue.uuidString)"
    }

    func position(for paper: PaperID) -> ReadingPosition? {
        guard let data = defaults.data(forKey: key(paper)) else { return nil }
        do {
            return try JSONDecoder().decode(ReadingPosition.self, from: data)
        } catch {
            Logger(subsystem: "com.carstensingh.margin", category: "reader").error("Stored reading position unreadable: \(error)")
            return nil
        }
    }

    func save(_ position: ReadingPosition, for paper: PaperID) {
        do {
            defaults.set(try JSONEncoder().encode(position), forKey: key(paper))
        } catch {
            Logger(subsystem: "com.carstensingh.margin", category: "reader").error("Reading position not stored: \(error)")
        }
    }

    func forget(_ paper: PaperID) {
        defaults.removeObject(forKey: key(paper))
    }
}
