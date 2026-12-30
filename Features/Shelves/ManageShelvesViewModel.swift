// View model for Manage shelves: the shelf list, reorder, rename, New shelf and delete.
import Observation
import SwiftUI

@MainActor
@Observable
final class ManageShelvesViewModel {
    private(set) var shelves: [ShelfSnapshot] = []
    var isReordering: Bool
    var isRenaming = false
    var isNamingShelf = false
    var nameText = ""
    @ObservationIgnored private var renamed: ShelfSnapshot?
    @ObservationIgnored private let services: LibraryServices
    @ObservationIgnored private let coordinator: LibraryCoordinator

    init(services: LibraryServices, coordinator: LibraryCoordinator, isReordering: Bool) {
        self.services = services
        self.coordinator = coordinator
        self.isReordering = isReordering
    }

    var canRename: Bool {
        guard let name = PaperFormatting.cleaned(nameText) else { return false }
        return name != renamed?.name
    }

    var canAdd: Bool {
        PaperFormatting.cleaned(nameText) != nil
    }

    func observe() async {
        await services.observeChanges { [weak self] in
            await self?.reload()
        }
    }

    func reload() async {
        do {
            shelves = try await services.repositories.shelves.all()
        } catch {
            services.record(error, "Shelves not loaded")
        }
    }

    func toggleReordering() {
        isReordering.toggle()
    }

    func move(from source: IndexSet, to destination: Int) async {
        var ordered = shelves
        ordered.move(fromOffsets: source, toOffset: destination)
        shelves = ordered
        do {
            try await services.repositories.shelves.reorder(ordered.map(\.id))
        } catch {
            services.record(error, "Shelves not reordered")
        }
    }

    func beginRename(_ shelf: ShelfSnapshot) {
        renamed = shelf
        nameText = shelf.name
        isRenaming = true
    }

    func rename() async {
        guard let renamed, canRename, let name = PaperFormatting.cleaned(nameText) else { return }
        do {
            try await services.repositories.shelves.rename(renamed.id, to: name)
        } catch {
            services.record(error, "Shelf not renamed")
        }
    }

    func beginNewShelf() {
        renamed = nil
        nameText = ""
        isNamingShelf = true
    }

    func addShelf() async {
        guard let name = PaperFormatting.cleaned(nameText) else { return }
        do {
            _ = try await services.repositories.shelves.insert(name: name)
        } catch {
            services.record(error, "Shelf not added")
        }
    }

    func delete(_ shelf: ShelfSnapshot) {
        coordinator.askToDelete(shelf)
    }
}
