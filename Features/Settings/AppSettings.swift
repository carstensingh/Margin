// App preferences kept in user defaults: appearance, default view, opening position and import shelf.
import Foundation

enum AppearanceChoice: String, CaseIterable, Sendable {
    case system
    case light
    case dark

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

extension ReadingFontChoice {
    var title: String {
        switch self {
        case .charter: "Charter"
        case .newYork: "New York"
        case .georgia: "Georgia"
        case .iowanOldStyle: "Iowan Old Style"
        }
    }
}

extension TextSizeChoice {
    var title: String {
        switch self {
        case .dynamicType: "Follows Dynamic Type"
        case .points16: "16 pt"
        case .points18: "18 pt"
        case .points20: "20 pt"
        case .points22: "22 pt"
        }
    }
}

extension OpenPositionChoice {
    var title: String {
        switch self {
        case .lastPosition: "Last position"
        case .bookmark: "Bookmark"
        }
    }
}

extension ScannedPDFChoice {
    var title: String {
        switch self {
        case .recognizeOnImport: "Recognize text on import"
        case .askEachTime: "Ask each time"
        case .never: "Never"
        }
    }
}

enum ImportShelfChoice: Sendable, Equatable {
    case askEachTime
    case unshelved
    case shelf(ShelfID)
}

extension ReadingMode {
    var title: String {
        switch self {
        case .reflowed: "Reflowed"
        case .column: "Column"
        }
    }
}

struct AppSettings: ReadingPreferences {
    let suiteName: String?

    init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    var appearance: AppearanceChoice {
        get { AppearanceChoice(rawValue: string("settings.appearance")) ?? .system }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "settings.appearance") }
    }

    var readingFont: ReadingFontChoice {
        get { ReadingFontChoice(rawValue: string("settings.readingFont")) ?? .charter }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "settings.readingFont") }
    }

    var textSize: TextSizeChoice {
        get { TextSizeChoice(rawValue: string("settings.textSize")) ?? .dynamicType }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "settings.textSize") }
    }

    var defaultView: ReadingMode {
        get { ReadingMode(rawValue: string("settings.defaultView")) ?? .reflowed }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "settings.defaultView") }
    }

    var openPapersAt: OpenPositionChoice {
        get { OpenPositionChoice(rawValue: string("settings.openPapersAt")) ?? .bookmark }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "settings.openPapersAt") }
    }

    var scannedPDFs: ScannedPDFChoice {
        get { ScannedPDFChoice(rawValue: string("settings.scannedPDFs")) ?? .recognizeOnImport }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "settings.scannedPDFs") }
    }

    var importShelf: ImportShelfChoice {
        get {
            let stored = string("settings.importShelf")
            if stored == "unshelved" { return .unshelved }
            if let id = UUID(uuidString: stored) { return .shelf(ShelfID(id)) }
            return .askEachTime
        }
        nonmutating set {
            switch newValue {
            case .askEachTime: defaults.set("ask", forKey: "settings.importShelf")
            case .unshelved: defaults.set("unshelved", forKey: "settings.importShelf")
            case .shelf(let id): defaults.set(id.rawValue.uuidString, forKey: "settings.importShelf")
            }
        }
    }

    private func string(_ key: String) -> String {
        defaults.string(forKey: key) ?? ""
    }
}
