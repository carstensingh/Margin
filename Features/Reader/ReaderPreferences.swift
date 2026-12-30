// Reading preferences the reader also writes: the Settings text size changed from the reader controls.
import Foundation

protocol ReaderPreferenceStoring: ReadingPreferences {
    var textSize: TextSizeChoice { get nonmutating set }
}

extension AppSettings: ReaderPreferenceStoring {}

extension TextSizeChoice {
    static let fixed: [TextSizeChoice] = allCases.filter { $0.points != nil }

    var smaller: TextSizeChoice? {
        let current = points ?? ReadingAppearance.baseSize
        return TextSizeChoice.fixed.last { ($0.points ?? 0) < current }
    }

    var larger: TextSizeChoice? {
        let current = points ?? ReadingAppearance.baseSize
        return TextSizeChoice.fixed.first { ($0.points ?? 0) > current }
    }
}

extension ReadingFontChoice {
    var face: ReadingFace {
        switch self {
        case .charter: .charter
        case .newYork: ReadingFace(regular: nil, bold: nil)
        case .georgia: ReadingFace(regular: "Georgia", bold: "Georgia-Bold")
        case .iowanOldStyle: ReadingFace(regular: "IowanOldStyle-Roman", bold: "IowanOldStyle-Bold")
        }
    }
}

struct ScanPreferenceExtractor: TextExtracting {
    let wrapped: any TextExtracting
    let preferences: any ReadingPreferences

    func extract(page: Int, of document: DocumentHandle) async throws -> PageText {
        let text = try await wrapped.extract(page: page, of: document)
        guard preferences.scannedPDFs == .never, text.source == .vision else { return text }
        throw ExtractionError.recognitionFailed(page)
    }
}
