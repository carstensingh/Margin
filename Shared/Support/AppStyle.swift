// Single source of DESIGN.md tokens: colors in both modes, type styles, spacing, radii and touch sizes.
import SwiftUI
import UIKit

enum AppStyle {
    static let page = dynamic(light: 0xF4EFE6, dark: 0x1C1916)
    static let elevated = dynamic(light: 0xFBF8F2, dark: 0x272320)
    static let sunken = dynamic(light: 0xEAE3D7, dark: 0x15130F)
    static let glass = dynamic(light: 0xFBF8F2, dark: 0x2A2622).opacity(0.85)
    static let paper = Color(uiColor: uiColor(0xFFFDF9))
    static let popupFill = Color(uiColor: uiColor(0xF7F3EC))
    static let inkPrimary = dynamic(light: 0x1F1B16, dark: 0xEDE6DA)
    static let inkSecondary = dynamic(light: 0x5B5349, dark: 0xB8AE9F)
    static let inkTertiary = dynamic(light: 0x736A5E, dark: 0x9A9184)
    static let inkOnAccent = dynamic(light: 0xFBF8F2, dark: 0x1C1916)
    static let lineHairline = dynamic(light: 0xDCD3C5, dark: 0x3B352E)
    static let lineStrong = dynamic(light: 0xB9AE9D, dark: 0x5A5248)
    static let accent = dynamic(light: 0x8B3A2F, dark: 0xDE9382)
    static let accentSoft = dynamic(light: 0xF1DDD7, dark: 0x4A2C27)
    static let success = dynamic(light: 0x4A6B4D, dark: 0x9FC4A1)
    static let error = dynamic(light: 0xA23E36, dark: 0xE89A91)
    static let scrim = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? uiColor(0x000000).withAlphaComponent(0.6)
            : uiColor(0x1F1B16).withAlphaComponent(0.4)
    })
    static let shadow = Color(uiColor: uiColor(0x1F1B16)).opacity(0.08)

    static func highlight(_ color: HighlightColor) -> Color {
        switch color {
        case .yellow: dynamic(light: 0xF3D97E, dark: 0x5A4D1C)
        case .rose: dynamic(light: 0xF2B8B0, dark: 0x5E3430)
        case .sage: dynamic(light: 0xC3D6B6, dark: 0x34482E)
        case .sky: dynamic(light: 0xB9D1E6, dark: 0x2C4258)
        }
    }

    enum TextStyle: CaseIterable, Sendable {
        case largeTitle, title2, title3, headline, body, subheadline, footnote, caption
        case paperTitle, shelfTitle, section, readingBody, cardTitle, quote

        var size: CGFloat {
            switch self {
            case .largeTitle: 34
            case .title2: 22
            case .title3: 20
            case .headline: 17
            case .body: 17
            case .subheadline: 15
            case .footnote: 13
            case .caption: 12
            case .paperTitle: 24
            case .shelfTitle: 22
            case .section: 20
            case .readingBody: 18
            case .cardTitle: 17
            case .quote: 16
            }
        }

        var lineHeight: CGFloat {
            switch self {
            case .largeTitle: 41
            case .title2: 28
            case .title3: 25
            case .headline: 22
            case .body: 22
            case .subheadline: 20
            case .footnote: 18
            case .caption: 16
            case .paperTitle: 30
            case .shelfTitle: 28
            case .section: 26
            case .readingBody: 28
            case .cardTitle: 22
            case .quote: 23
            }
        }

        var isReading: Bool {
            switch self {
            case .paperTitle, .shelfTitle, .section, .readingBody, .cardTitle, .quote: true
            default: false
            }
        }

        var isBold: Bool {
            switch self {
            case .largeTitle, .title2, .paperTitle, .shelfTitle, .section, .cardTitle: true
            default: false
            }
        }

        var isSemibold: Bool {
            switch self {
            case .title3, .headline: true
            default: false
            }
        }

        var relativeStyle: Font.TextStyle {
            switch self {
            case .largeTitle: .largeTitle
            case .title2, .shelfTitle: .title2
            case .title3, .section: .title3
            case .headline, .cardTitle: .headline
            case .body, .readingBody: .body
            case .subheadline: .subheadline
            case .footnote: .footnote
            case .caption: .caption
            case .paperTitle: .title
            case .quote: .callout
            }
        }
    }

    static let readingFontRegular = "Charter-Roman"
    static let readingFontBold = "Charter-Bold"

    static func font(_ style: TextStyle, scale: CGFloat = 1) -> Font {
        let size = style.size * scale
        if style.isReading {
            let name = style.isBold ? readingFontBold : readingFontRegular
            return .custom(name, size: size, relativeTo: style.relativeStyle)
        }
        let weight: Font.Weight = style.isBold ? .bold : (style.isSemibold ? .semibold : .regular)
        return .system(size: size, weight: weight, design: .default)
    }

    static func lineSpacing(_ style: TextStyle, scale: CGFloat = 1) -> CGFloat {
        let size = UIFontMetrics(forTextStyle: uiTextStyle(style.relativeStyle)).scaledValue(for: style.size * scale)
        let name = style.isBold ? readingFontBold : readingFontRegular
        let font = style.isReading
            ? (UIFont(name: name, size: size) ?? UIFont.systemFont(ofSize: size))
            : UIFont.systemFont(ofSize: size)
        return max(style.lineHeight * scale - font.lineHeight, 0)
    }

    enum Spacing {
        static let x4: CGFloat = 4
        static let x8: CGFloat = 8
        static let x10: CGFloat = 10
        static let x12: CGFloat = 12
        static let x14: CGFloat = 14
        static let x16: CGFloat = 16
        static let x20: CGFloat = 20
        static let x22: CGFloat = 22
        static let x24: CGFloat = 24
        static let x32: CGFloat = 32
        static let screenGutter: CGFloat = 16
        static let contentGutter: CGFloat = 20
        static let readerTextGutter: CGFloat = 28
    }

    enum Radius {
        static let cover: CGFloat = 6
        static let card: CGFloat = 12
        static let chip: CGFloat = 20
        static let popup: CGFloat = 20
        static let glassButton: CGFloat = 22
        static let confirmationCard: CGFloat = 28
        static let toolbar: CGFloat = 28
        static let menu: CGFloat = 30
        static let sheetTop: CGFloat = 32
    }

    enum Size {
        static let touchTarget: CGFloat = 44
        static let smallIcon: CGFloat = 18
        static let icon: CGFloat = 24
        static let glassButton: CGFloat = 44
        static let primaryButton = CGSize(width: 240, height: 50)
        static let buttonHeight: CGFloat = 50
        static let listRowHeight: CGFloat = 44
        static let highlightChip: CGFloat = 36
        static let highlightChipPitch: CGFloat = 48
        static let paperCardCover: CGFloat = 150
        static let paperListRow: CGFloat = 90
        static let readerControlsSheet: CGFloat = 360
        static let popupWidth: CGFloat = 370
    }

    private static func uiTextStyle(_ style: Font.TextStyle) -> UIFont.TextStyle {
        switch style {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? uiColor(dark) : uiColor(light)
        })
    }

    private static func uiColor(_ hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
