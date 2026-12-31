// Glass chrome of the reader: circular icon buttons, the Jump back pill and the bottom toolbar.
import SwiftUI

struct ReaderGlassButton: View {
    let symbol: String
    let label: String
    var tint = ReadingStyle.inkPrimary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: ReadingStyle.pillHeight, height: ReadingStyle.pillHeight)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(label)
    }
}

struct ReaderJumpBackPill: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: ReadingStyle.iconSize, height: ReadingStyle.iconSize)
                Text(label)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(ReadingStyle.accent)
            .padding(.leading, 12)
            .padding(.trailing, 16)
            .frame(height: ReadingStyle.pillHeight)
            .background(ReadingStyle.accentSoft, in: .capsule)
            .overlay(Capsule().strokeBorder(ReadingStyle.accent, lineWidth: 1))
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }
}

struct ReaderToolbar: View {
    let outlineEnabled: Bool
    let figuresEnabled: Bool
    let onLibrary: () -> Void
    let onOutline: () -> Void
    let onBookmark: () -> Void
    let onHighlights: () -> Void
    let onFigures: () -> Void
    let onReading: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            item("book", "Library", onLibrary)
            item("line.3.horizontal", "Outline", onOutline)
                .disabled(!outlineEnabled)
                .opacity(outlineEnabled ? 1 : 0.4)
            item("bookmark", "Go to bookmark", onBookmark)
            item("highlighter", "Highlights", onHighlights)
            item("photo", "Figures", onFigures)
                .disabled(!figuresEnabled)
                .opacity(figuresEnabled ? 1 : 0.4)
            item("textformat.size", "Reading", onReading)
        }
        .padding(8)
        .frame(height: 60)
        .glassEffect(.regular, in: .capsule)
    }

    private func item(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(ReadingStyle.inkPrimary)
                .frame(width: ReadingStyle.pillHeight, height: ReadingStyle.pillHeight)
                .contentShape(.rect)
        }
        .buttonStyle(StillButtonStyle())
        .frame(maxWidth: .infinity)
        .accessibilityLabel(label)
    }
}

struct StillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}
