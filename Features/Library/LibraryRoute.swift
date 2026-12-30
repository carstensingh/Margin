// Routes of the library flow and the routing seam the app coordinator provides to it.
import Foundation

enum ShelfScope: Hashable, Sendable {
    case shelf(ShelfID)
    case unshelved
}

enum SettingsChoiceKind: Hashable, Sendable {
    case appearance
    case readingFont
    case textSize
    case defaultView
    case openPapersAt
    case scannedPDFs
    case importShelf

    var title: String {
        switch self {
        case .appearance: "Appearance"
        case .readingFont: "Reading font"
        case .textSize: "Text size"
        case .defaultView: "Default view"
        case .openPapersAt: "Open papers at"
        case .scannedPDFs: "Scanned PDFs"
        case .importShelf: "Shelf for new imports"
        }
    }
}

enum LibraryRoute: Hashable, Sendable {
    case shelf(ShelfScope)
    case paperInfo(PaperID)
    case settings
    case settingsChoice(SettingsChoiceKind)
    case privacy
    case manageShelves(reordering: Bool)
}

@MainActor
protocol LibraryNavigating: LibraryRouting {
    func push(_ route: LibraryRoute)
    func pop()
}

extension AppCoordinator: LibraryNavigating {
    func push(_ route: LibraryRoute) {
        path.append(route)
    }
}
