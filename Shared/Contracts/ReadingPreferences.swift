// Reading preferences the reader reads from Settings: font, text size, default view, opening position, scans.
import Foundation

enum ReadingFontChoice: String, CaseIterable, Sendable {
    case charter
    case newYork
    case georgia
    case iowanOldStyle
}

enum TextSizeChoice: String, CaseIterable, Sendable {
    case dynamicType
    case points16
    case points18
    case points20
    case points22

    var points: Int? {
        switch self {
        case .dynamicType: nil
        case .points16: 16
        case .points18: 18
        case .points20: 20
        case .points22: 22
        }
    }
}

enum OpenPositionChoice: String, CaseIterable, Sendable {
    case lastPosition
    case bookmark
}

enum ScannedPDFChoice: String, CaseIterable, Sendable {
    case recognizeOnImport
    case askEachTime
    case never
}

protocol ReadingPreferences: Sendable {
    var readingFont: ReadingFontChoice { get }
    var textSize: TextSizeChoice { get }
    var defaultView: ReadingMode { get }
    var openPapersAt: OpenPositionChoice { get }
    var scannedPDFs: ScannedPDFChoice { get }
}
