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

    static let textGutter = AppStyle.Spacing.readerTextGutter
    static let blockSpacing: CGFloat = 16
    static let reflowedTopInset: CGFloat = 80
    static let chromeBand: CGFloat = 50
    static let controlsSheetHeight = AppStyle.Size.readerControlsSheet
    static let popupWidth = AppStyle.Size.popupWidth
    static let popupRadius = AppStyle.Radius.popup
    static let popupImageFill = AppStyle.popupFill
    static let reflowedHandleDot: CGFloat = 12
    static let noteIcon: CGFloat = 16
    static let noteLine: CGFloat = 18
    static let reflowedBottomFade: CGFloat = 114
    static let columnTopInset: CGFloat = 58
    static let columnBottomInset: CGFloat = 88
    static let columnTrailingInset: CGFloat = 34
    static let pillHeight = AppStyle.Size.glassButton
    static let pillTrailing: CGFloat = 24
    static let pillBottom: CGFloat = 80
    static let iconSize = AppStyle.Size.icon
    static let cropSpacing: CGFloat = 8
    static let placeholderSpacing: CGFloat = 12
    static let fallbackPageSize = CGSize(width: 612, height: 792)
    static let cropRadius = AppStyle.Radius.cover
    static let columnWidth: CGFloat = 346
    static let panFade: CGFloat = 24
    static let panIndicator = CGSize(width: 6, height: 3)
    static let panIndicatorBottom: CGFloat = 4
    static let panExtraHeight: CGFloat = 8
    static let footnoteRule = CGSize(width: 48, height: 1)

    static let markRadius: CGFloat = 4
    static let pageSelectionOpacity = 0.25
    static let handleStem = CGSize(width: 2, height: 2)
    static let handleDot: CGFloat = 10
    static let markOutset: CGFloat = 2
    static let scriptScale: CGFloat = 0.65
    static let superscriptRise: CGFloat = 0.33
    static let subscriptDrop: CGFloat = -0.15
    static let bodySize = AppStyle.TextStyle.readingBody.size
    static let bodyLine = AppStyle.TextStyle.readingBody.lineHeight
    static let sectionSize = AppStyle.TextStyle.section.size
    static let sectionLine = AppStyle.TextStyle.section.lineHeight
    static let quoteSize = AppStyle.TextStyle.quote.size
    static let quoteLine = AppStyle.TextStyle.quote.lineHeight

    static func body(scale: CGFloat, face: ReadingFace = .charter) -> Font {
        reading(face.regular, size: bodySize * scale, weight: .regular, relativeTo: .body)
    }

    static func uiFont(size: CGFloat, scale: CGFloat, style: UIFont.TextStyle, face: ReadingFace = .charter) -> UIFont {
        let scaled = UIFontMetrics(forTextStyle: style).scaledValue(for: size * scale)
        if let name = face.regular, let font = UIFont(name: name, size: scaled) {
            return font
        }
        let system = UIFont.systemFont(ofSize: scaled)
        return system.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: scaled) } ?? system
    }

    static func section(scale: CGFloat, face: ReadingFace = .charter) -> Font {
        reading(face.bold, size: sectionSize * scale, weight: .bold, relativeTo: .title3)
    }

    static func quote(scale: CGFloat, face: ReadingFace = .charter) -> Font {
        reading(face.regular, size: quoteSize * scale, weight: .regular, relativeTo: .callout)
    }

    private static func reading(_ name: String?, size: CGFloat, weight: Font.Weight, relativeTo style: Font.TextStyle) -> Font {
        if let name, UIFont(name: name, size: size) != nil {
            return .custom(name, size: size, relativeTo: style)
        }
        return .system(size: size, weight: weight, design: .serif)
    }
}
