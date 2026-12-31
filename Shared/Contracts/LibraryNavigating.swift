// Library flow routes and the navigation seam the app coordinator provides to the library coordinator.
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
