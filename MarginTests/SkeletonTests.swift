// Smoke tests confirming the Margin skeleton links and shared value types behave.
import Foundation
import Testing
@testable import Margin

struct SkeletonTests {
    @Test func typedIdentifiersCompareByValue() {
        let raw = UUID()
        #expect(PaperID(raw) == PaperID(raw))
        #expect(PaperID() != PaperID())
    }

    @Test func highlightPaletteMatchesDesign() {
        #expect(HighlightColor.allCases == [.yellow, .rose, .sage, .sky])
        #expect(HighlightColor.allCases.map(\.shape) == [.circle, .square, .triangle, .diamond])
    }
}

struct AppStyleTests {
    @Test func everyTextStyleHasFontAndLineHeightAboveSize() {
        for style in AppStyle.TextStyle.allCases {
            #expect(style.lineHeight > style.size)
            _ = AppStyle.font(style)
        }
    }

    @Test func highlightColorsMapToTokens() {
        #expect(HighlightColor.allCases.map(AppStyle.highlight).count == 4)
    }
}
