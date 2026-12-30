// View model for Shelf detail: filters, sort, rename, delete and removing papers from the shelf.
import Foundation
import Observation

@MainActor
@Observable
final class ShelfDetailViewModel {
    let scope: ShelfScope
    private(set) var title = ""
    private(set) var papers: [PaperSnapshot] = []
    private(set) var choice: ShelfViewChoice
    private(set) var shelf: ShelfSnapshot?
    var isRenaming = false
    var renameText = ""
    @ObservationIgnored private var unfiltered: [PaperSnapshot] = []
    @ObservationIgnored private let services: LibraryServices
    @ObservationIgnored private let coordinator: LibraryCoordinator

    init(scope: ShelfScope, services: LibraryServices, coordinator: LibraryCoordinator) {
        self.scope = scope
        self.services = services
        self.coordinator = coordinator
        choice = services.shelfPreferences.choice(for: scope)
        if scope == .unshelved {
            title = "Unshelved"
        }
    }

    var canManage: Bool {
        scope != .unshelved
    }

    var canRename: Bool {
        guard let name = PaperFormatting.cleaned(renameText) else { return false }
        return name != shelf?.name
    }

    func observe() async {
        await services.observeChanges { [weak self] in
            await self?.reload()
        }
    }

    func reload() async {
        do {
            switch scope {
            case .shelf(let id):
                shelf = try await services.repositories.shelves.all().first { $0.id == id }
                guard let shelf else {
                    unfiltered = []
                    papers = []
                    return
                }
                title = shelf.name
                unfiltered = try await services.repositories.papers.papers(on: id)
            case .unshelved:
                unfiltered = try await services.repositories.papers.all(sortedBy: .dateAdded).filter(\.shelfIDs.isEmpty)
            }
            papers = ShelfDetailViewModel.arranged(unfiltered, by: choice)
        } catch {
            services.record(error, "Shelf not loaded")
        }
    }

    func toggleUnread() {
        choice.unreadOnly.toggle()
        applyChoice()
    }

    func toggleHighlighted() {
        choice.highlightedOnly.toggle()
        applyChoice()
    }

    func pick(_ sort: ShelfSort) {
        if choice.sort == sort {
            choice.isReversed.toggle()
        } else {
            choice.sort = sort
            choice.isReversed = false
        }
        applyChoice()
    }

    static func arranged(_ papers: [PaperSnapshot], by choice: ShelfViewChoice) -> [PaperSnapshot] {
        let kept = papers.filter { paper in
            (!choice.unreadOnly || paper.lastOpened == nil) && (!choice.highlightedOnly || paper.highlightCount > 0)
        }
        let sorted = kept.sorted { first, second in
            switch choice.sort {
            case .dateAdded:
                return first.dateAdded > second.dateAdded
            case .title:
                return first.title.localizedStandardCompare(second.title) == .orderedAscending
            case .year:
                if first.year == second.year { return first.dateAdded > second.dateAdded }
                guard let firstYear = first.year else { return false }
                guard let secondYear = second.year else { return true }
                return firstYear > secondYear
            }
        }
        return choice.isReversed ? sorted.reversed() : sorted
    }

    func beginRename() {
        renameText = shelf?.name ?? ""
        isRenaming = true
    }

    func rename() async {
        guard let shelf, canRename, let name = PaperFormatting.cleaned(renameText) else { return }
        do {
            try await services.repositories.shelves.rename(shelf.id, to: name)
        } catch {
            services.record(error, "Shelf not renamed")
        }
    }

    func removeFromShelf(_ paper: PaperSnapshot) async {
        guard case .shelf(let id) = scope else { return }
        do {
            try await services.repositories.shelves.remove(paper: paper.id, from: id)
        } catch {
            services.record(error, "Paper not removed from shelf")
        }
    }

    func open(_ paper: PaperSnapshot) {
        coordinator.openPaper(paper.id)
    }

    func showInfo(_ paper: PaperSnapshot) {
        coordinator.show(.paperInfo(paper.id))
    }

    func move(_ paper: PaperSnapshot) {
        coordinator.editShelves(of: paper)
    }

    func remove(_ paper: PaperSnapshot) {
        coordinator.askToRemove(paper)
    }

    func reorderShelves() {
        coordinator.show(.manageShelves(reordering: true))
    }

    func deleteShelf() {
        guard let shelf else { return }
        coordinator.askToDelete(shelf, popsOnConfirm: true)
    }

    private func applyChoice() {
        services.shelfPreferences.save(choice, for: scope)
        papers = ShelfDetailViewModel.arranged(unfiltered, by: choice)
    }
}
