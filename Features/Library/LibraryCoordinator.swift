// Coordinator for the library flow: pushes, sheets, the file importer, alerts and paper removal.
import Foundation
import Observation

struct PaperRemoval: Equatable {
    let paper: PaperSnapshot
    let popsOnConfirm: Bool

    var title: String {
        PaperFormatting.removalTitle(highlightCount: paper.highlightCount)
    }
}

struct ShelfDeletion: Equatable {
    let shelf: ShelfSnapshot
    let popsOnConfirm: Bool
}

@MainActor
@Observable
final class LibraryCoordinator {
    let services: LibraryServices
    var isImporterPresented = false
    var importSheet: ImportSheetViewModel?
    var shelfPicker: ShelfPickerModel?
    var removal: PaperRemoval?
    var shelfDeletion: ShelfDeletion?
    var message: UserMessage?
    var appearance: AppearanceChoice
    @ObservationIgnored private let router: any LibraryNavigating
    @ObservationIgnored private var pendingImports: [(url: URL, origin: ImportOrigin)] = []

    init(services: LibraryServices, router: any LibraryNavigating) {
        self.services = services
        self.router = router
        appearance = services.settings.appearance
    }

    func makeLibraryModel() -> LibraryViewModel {
        LibraryViewModel(services: services, coordinator: self)
    }

    func makeShelfModel(for scope: ShelfScope) -> ShelfDetailViewModel {
        ShelfDetailViewModel(scope: scope, services: services, coordinator: self)
    }

    func makePaperInfoModel(for paper: PaperID) -> PaperInfoViewModel {
        PaperInfoViewModel(paperID: paper, services: services, coordinator: self)
    }

    func makeSettingsModel() -> SettingsViewModel {
        SettingsViewModel(services: services, coordinator: self)
    }

    func makeManageShelvesModel(reordering: Bool) -> ManageShelvesViewModel {
        ManageShelvesViewModel(services: services, coordinator: self, isReordering: reordering)
    }

    func openPaper(_ id: PaperID) {
        router.showReader(id)
    }

    func showHighlights(_ id: PaperID) {
        router.showHighlights(id)
    }

    func show(_ route: LibraryRoute) {
        router.push(route)
    }

    func pop() {
        router.pop()
    }

    func startImport() {
        isImporterPresented = true
    }

    func importFiles(_ urls: [URL], origin: ImportOrigin) async {
        pendingImports.append(contentsOf: urls.map { ($0, origin) })
        await advanceImports()
    }

    func origin(of url: URL) -> ImportOrigin {
        services.inbox.contains(url) ? .shared : .files
    }

    func completeImport(_ model: ImportSheetViewModel) async {
        do {
            _ = try await model.add()
        } catch {
            message = LibraryCoordinator.message(for: error)
            record(error)
        }
        importSheet = nil
        await advanceImports()
    }

    func cancelImport() async {
        if let url = importSheet?.url {
            services.inbox.discard(url)
        }
        importSheet = nil
        await advanceImports()
    }

    func dismissMessage() async {
        message = nil
        await advanceImports()
    }

    func editShelves(of paper: PaperSnapshot) {
        shelfPicker = ShelfPickerModel(paper: paper, services: services)
    }

    func askToRemove(_ paper: PaperSnapshot, popsOnConfirm: Bool = false) {
        removal = PaperRemoval(paper: paper, popsOnConfirm: popsOnConfirm)
    }

    func confirmRemoval(_ pending: PaperRemoval? = nil) async {
        guard let removal = pending ?? removal else { return }
        self.removal = nil
        do {
            try await services.repositories.papers.delete(removal.paper.id)
            try services.fileStore.delete(fileName: removal.paper.fileName)
            try services.textCache.removeAll(for: removal.paper.id)
        } catch {
            services.record(error, "Paper not fully removed")
        }
        if removal.popsOnConfirm {
            router.pop()
        }
    }

    func askToDelete(_ shelf: ShelfSnapshot, popsOnConfirm: Bool = false) {
        shelfDeletion = ShelfDeletion(shelf: shelf, popsOnConfirm: popsOnConfirm)
    }

    func confirmShelfDeletion(_ pending: ShelfDeletion? = nil) async {
        guard let shelfDeletion = pending ?? shelfDeletion else { return }
        self.shelfDeletion = nil
        let id = shelfDeletion.shelf.id
        do {
            try await services.repositories.shelves.delete(id)
            services.shelfPreferences.forget(id)
            if services.settings.importShelf == .shelf(id) {
                services.settings.importShelf = .askEachTime
            }
        } catch {
            services.record(error, "Shelf not deleted")
        }
        if shelfDeletion.popsOnConfirm {
            router.pop()
        }
    }

    static func message(for error: any Error) -> UserMessage {
        switch error as? ImportError {
        case .duplicate: UserMessage(title: "This paper is already in your library", detail: nil)
        case .unsupported: UserMessage(title: "Only PDF files can be imported", detail: nil)
        default: UserMessage(title: "This file can't be opened", detail: nil)
        }
    }

    private func advanceImports() async {
        while importSheet == nil, message == nil, !pendingImports.isEmpty {
            let next = pendingImports.removeFirst()
            await begin(next.url, origin: next.origin)
        }
    }

    private func begin(_ url: URL, origin: ImportOrigin) async {
        do {
            guard PDFImportHandler.accepts(url) else {
                throw ImportError.unsupported(url.pathExtension)
            }
            let facts = try services.inspector.facts(at: url)
            if let shelves = try await presetShelves() {
                _ = try await services.importer.importFile(at: url, to: shelves)
            } else {
                importSheet = ImportSheetViewModel(url: url, origin: origin, facts: facts, services: services)
            }
        } catch {
            services.inbox.discard(url)
            message = LibraryCoordinator.message(for: error)
            record(error)
        }
    }

    private func presetShelves() async throws -> [ShelfID]? {
        switch services.settings.importShelf {
        case .askEachTime:
            return nil
        case .unshelved:
            return []
        case .shelf(let id):
            let exists = try await services.repositories.shelves.all().contains { $0.id == id }
            return exists ? [id] : nil
        }
    }

    private func record(_ error: any Error) {
        if !(error is ImportError) {
            services.record(error, "Import failed")
        }
    }
}
