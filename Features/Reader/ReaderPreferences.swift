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
