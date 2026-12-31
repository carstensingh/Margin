// Makes the app coordinator the library flow's navigator by pushing library routes onto its path.
import Foundation

extension AppCoordinator: LibraryNavigating {
    func push(_ route: LibraryRoute) {
        path.append(route)
    }
}
