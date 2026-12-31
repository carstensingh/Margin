// View model for Settings: current preference values, shelf count and app version.
import Foundation
import Observation

struct SettingsOption: Identifiable, Equatable {
    let id: String
    let title: String
    let isSelected: Bool
}

@MainActor
@Observable
final class SettingsViewModel {
    let version: String
    private(set) var shelves: [ShelfSnapshot] = []
    private(set) var appearance: AppearanceChoice
    private(set) var readingFont: ReadingFontChoice
    private(set) var textSize: TextSizeChoice
    private(set) var defaultView: ReadingMode
    private(set) var openPapersAt: OpenPositionChoice
    private(set) var scannedPDFs: ScannedPDFChoice
    private(set) var storedImportShelf: ImportShelfChoice
    @ObservationIgnored private let services: LibraryServices
    @ObservationIgnored private let coordinator: LibraryCoordinator

    init(services: LibraryServices, coordinator: LibraryCoordinator, version: String = SettingsViewModel.bundleVersion) {
        self.services = services
        self.coordinator = coordinator
        self.version = version
        let settings = services.settings
        appearance = settings.appearance
        readingFont = settings.readingFont
        textSize = settings.textSize
        defaultView = settings.defaultView
        openPapersAt = settings.openPapersAt
        scannedPDFs = settings.scannedPDFs
        storedImportShelf = settings.importShelf
    }

    private func readSettings() {
        let settings = services.settings
        appearance = settings.appearance
        readingFont = settings.readingFont
        textSize = settings.textSize
        defaultView = settings.defaultView
        openPapersAt = settings.openPapersAt
        scannedPDFs = settings.scannedPDFs
        storedImportShelf = settings.importShelf
    }

    static var bundleVersion: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = info["CFBundleShortVersionString"] as? String ?? ""
        let build = info["CFBundleVersion"] as? String ?? ""
        return "\(short) (\(build))"
    }

    var manageShelvesValue: String {
        PaperFormatting.shelfCount(shelves.count)
    }

    func observe() async {
        await services.observeChanges { [weak self] in
            await self?.reload()
        }
    }

    func reload() async {
        do {
            shelves = try await services.repositories.shelves.all()
            readSettings()
        } catch {
            services.record(error, "Settings not loaded")
        }
    }

    func value(for kind: SettingsChoiceKind) -> String {
        options(for: kind).first(where: \.isSelected)?.title ?? ""
    }

    func options(for kind: SettingsChoiceKind) -> [SettingsOption] {
        switch kind {
        case .appearance:
            return AppearanceChoice.allCases.map { option($0.rawValue, $0.title, $0 == appearance) }
        case .readingFont:
            return ReadingFontChoice.allCases.map { option($0.rawValue, $0.title, $0 == readingFont) }
        case .textSize:
            return TextSizeChoice.allCases.map { option($0.rawValue, $0.title, $0 == textSize) }
        case .defaultView:
            return ReadingMode.allCases.map { option($0.rawValue, $0.title, $0 == defaultView) }
        case .openPapersAt:
            return OpenPositionChoice.allCases.map { option($0.rawValue, $0.title, $0 == openPapersAt) }
        case .scannedPDFs:
            return ScannedPDFChoice.allCases.map { option($0.rawValue, $0.title, $0 == scannedPDFs) }
        case .importShelf:
            let current = importShelf
            return [
                option("ask", "Ask each time", current == .askEachTime),
                option("unshelved", "Unshelved", current == .unshelved)
            ] + shelves.map { option($0.id.rawValue.uuidString, $0.name, current == .shelf($0.id)) }
        }
    }

    func select(_ option: SettingsOption, for kind: SettingsChoiceKind) {
        let settings = services.settings
        switch kind {
        case .appearance:
            guard let choice = AppearanceChoice(rawValue: option.id) else { return }
            settings.appearance = choice
            appearance = choice
            coordinator.appearance = choice
        case .readingFont:
            guard let choice = ReadingFontChoice(rawValue: option.id) else { return }
            settings.readingFont = choice
            readingFont = choice
        case .textSize:
            guard let choice = TextSizeChoice(rawValue: option.id) else { return }
            settings.textSize = choice
            textSize = choice
        case .defaultView:
            guard let choice = ReadingMode(rawValue: option.id) else { return }
            settings.defaultView = choice
            defaultView = choice
        case .openPapersAt:
            guard let choice = OpenPositionChoice(rawValue: option.id) else { return }
            settings.openPapersAt = choice
            openPapersAt = choice
        case .scannedPDFs:
            guard let choice = ScannedPDFChoice(rawValue: option.id) else { return }
            settings.scannedPDFs = choice
            scannedPDFs = choice
        case .importShelf:
            let choice: ImportShelfChoice
            if let id = UUID(uuidString: option.id) {
                choice = .shelf(ShelfID(id))
            } else {
                choice = option.id == "unshelved" ? .unshelved : .askEachTime
            }
            settings.importShelf = choice
            storedImportShelf = choice
        }
    }

    func showChoice(_ kind: SettingsChoiceKind) {
        coordinator.show(.settingsChoice(kind))
    }

    func showManageShelves() {
        coordinator.show(.manageShelves(reordering: false))
    }

    func showPrivacy() {
        coordinator.show(.privacy)
    }

    private var importShelf: ImportShelfChoice {
        let stored = storedImportShelf
        if case .shelf(let id) = stored, !shelves.contains(where: { $0.id == id }) {
            return .askEachTime
        }
        return stored
    }

    private func option(_ id: String, _ title: String, _ isSelected: Bool) -> SettingsOption {
        SettingsOption(id: id, title: title, isSelected: isSelected)
    }
}
