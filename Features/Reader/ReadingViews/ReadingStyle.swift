// Reading view metrics and Charter type styles; colors come from the shared AppStyle tokens.
import SwiftUI
import UIKit

enum ReadingStyle {
    static let page = AppStyle.page
    static let sunken = AppStyle.sunken
    static let paper = AppStyle.paper
    static let inkPrimary = AppStyle.inkPrimary
    static let inkSecondary = AppStyle.inkSecondary
    static let inkTertiary = AppStyle.inkTertiary
    static let accent = AppStyle.accent
    static let accentSoft = AppStyle.accentSoft
    static let onAccent = AppStyle.inkOnAccent
    static let glass = AppStyle.glass
    static let elevated = AppStyle.elevated
    static let lineStrong = AppStyle.lineStrong
    static let error = AppStyle.error
    static let hairline = AppStyle.lineHairline
    static let shadow = AppStyle.shadow

    static let textGutter: CGFloat = 28
    static let blockSpacing: CGFloat = 16
    static let reflowedTopInset: CGFloat = 80
    static let reflowedBottomFade: CGFloat = 114
    static let columnTopInset: CGFloat = 58
    static let columnBottomInset: CGFloat = 88
    static let columnTrailingInset: CGFloat = 34
    static let pillHeight: CGFloat = 44
    static let pillTrailing: CGFloat = 24
    static let pillBottom: CGFloat = 80
    static let iconSize: CGFloat = 24
    static let cropSpacing: CGFloat = 8
    static let placeholderSpacing: CGFloat = 12
    static let fallbackPageSize = CGSize(width: 612, height: 792)
    static let cropRadius: CGFloat = 6
    static let columnWidth: CGFloat = 346
    static let panFade: CGFloat = 24
    static let panIndicator = CGSize(width: 6, height: 3)
    static let panIndicatorBottom: CGFloat = 4
    static let panExtraHeight: CGFloat = 8
    static let footnoteRule = CGSize(width: 48, height: 1)

    static let markRadius: CGFloat = 4
    static let markOutset: CGFloat = 2
    static let scriptScale: CGFloat = 0.65
    static let superscriptRise: CGFloat = 0.33
    static let subscriptDrop: CGFloat = -0.15
    static let bodySize: CGFloat = 18
    static let bodyLine: CGFloat = 28
    static let sectionSize: CGFloat = 20
    static let sectionLine: CGFloat = 26
    static let quoteSize: CGFloat = 16
    static let quoteLine: CGFloat = 23

    static func body(scale: CGFloat) -> Font {
        reading("Charter-Roman", size: bodySize * scale, weight: .regular, relativeTo: .body)
    }

    static func uiBody(scale: CGFloat) -> UIFont {
        let size = UIFontMetrics(forTextStyle: .body).scaledValue(for: bodySize * scale)
        return UIFont(name: "Charter-Roman", size: size) ?? UIFont.systemFont(ofSize: size)
    }

    static func bodyLeading(line: CGFloat, scale: CGFloat) -> CGFloat {
        let size = UIFontMetrics(forTextStyle: .body).scaledValue(for: bodySize * scale)
        let font = UIFont(name: "Charter-Roman", size: size) ?? UIFont.systemFont(ofSize: size)
        return max(line - font.lineHeight, 0)
    }

    static func section(scale: CGFloat) -> Font {
        reading("Charter-Bold", size: sectionSize * scale, weight: .bold, relativeTo: .title3)
    }

    static func quote(scale: CGFloat) -> Font {
        reading("Charter-Roman", size: quoteSize * scale, weight: .regular, relativeTo: .callout)
    }

    private static func reading(_ name: String, size: CGFloat, weight: Font.Weight, relativeTo style: Font.TextStyle) -> Font {
        if UIFont(name: name, size: size) != nil {
            return .custom(name, size: size, relativeTo: style)
        }
        return .system(size: size, weight: weight, design: .serif)
    }
}
