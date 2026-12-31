// Row titles of the Settings choice screens in the library flow.
import Foundation

extension SettingsChoiceKind {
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
