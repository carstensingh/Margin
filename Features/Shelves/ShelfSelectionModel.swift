// Observable shelf selection shared by the Import sheet and the shelf picker, with inline New shelf.
import Foundation
import Observation

@MainActor
@Observable
final class ShelfSelectionModel {
    private(set) var shelves: [ShelfSnapshot] = []
    private(set) var selected: Set<ShelfID>
    var isNamingShelf = false
    var newShelfName = ""
    @ObservationIgnored private let services: LibraryServices

    init(services: LibraryServices, selected: Set<ShelfID> = []) {
        self.services = services
        self.selected = selected
    }

    var orderedSelection: [ShelfID] {
        shelves.map(\.id).filter(selected.contains)
    }

    var canAddShelf: Bool {
        PaperFormatting.cleaned(newShelfName) != nil
    }

    func isSelected(_ shelf: ShelfSnapshot) -> Bool {
        selected.contains(shelf.id)
    }

    func load() async {
        do {
            shelves = try await services.repositories.shelves.all()
        } catch {
            services.record(error, "Shelves not loaded")
        }
    }

    func toggle(_ shelf: ShelfSnapshot) {
        if selected.contains(shelf.id) {
            selected.remove(shelf.id)
        } else {
            selected.insert(shelf.id)
        }
    }

    func beginNewShelf() {
        newShelfName = ""
        isNamingShelf = true
    }

    func addShelf() async {
        guard let name = PaperFormatting.cleaned(newShelfName) else { return }
        newShelfName = ""
        do {
            let id = try await services.repositories.shelves.insert(name: name)
            selected.insert(id)
            await load()
        } catch {
            services.record(error, "Shelf not added")
        }
    }
}
