// View model for the Library screen: shelves with their papers, unshelved papers and Continue reading.
import Foundation
import Observation

struct ShelfSection: Identifiable, Equatable {
    let scope: ShelfScope
    let title: String
    let papers: [PaperSnapshot]

    var id: ShelfScope { scope }
}

@MainActor
@Observable
final class LibraryViewModel {
    private(set) var sections: [ShelfSection] = []
    private(set) var continueReading: PaperSnapshot?
    private(set) var hasPapers = false
    private(set) var isLoaded = false
    @ObservationIgnored private let services: LibraryServices
    @ObservationIgnored private let coordinator: LibraryCoordinator

    init(services: LibraryServices, coordinator: LibraryCoordinator) {
        self.services = services
        self.coordinator = coordinator
    }

    func observe() async {
        await services.observeChanges { [weak self] in
            await self?.reload()
        }
    }

    func reload() async {
        do {
            let papers = try await services.repositories.papers.all(sortedBy: .dateAdded)
            let shelves = try await services.repositories.shelves.all()
            var built = shelves.map { shelf in
                ShelfSection(
                    scope: .shelf(shelf.id),
                    title: shelf.name,
                    papers: papers.filter { $0.shelfIDs.contains(shelf.id) }
                )
            }
            let unshelved = papers.filter(\.shelfIDs.isEmpty)
            if !unshelved.isEmpty {
                built.append(ShelfSection(scope: .unshelved, title: "Unshelved", papers: unshelved))
            }
            sections = built
            continueReading = papers
                .filter { $0.lastOpened != nil }
                .max { ($0.lastOpened ?? .distantPast) < ($1.lastOpened ?? .distantPast) }
            hasPapers = !papers.isEmpty
            isLoaded = true
        } catch {
            services.record(error, "Library not loaded")
        }
    }

    func open(_ paper: PaperSnapshot) {
        coordinator.openPaper(paper.id)
    }

    func openShelf(_ section: ShelfSection) {
        coordinator.show(.shelf(section.scope))
    }

    func showSettings() {
        coordinator.show(.settings)
    }

    func startImport() {
        coordinator.startImport()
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
}
