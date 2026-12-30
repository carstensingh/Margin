// Page-sized placeholder shown by both reading views when a page cannot be rendered, per 06c.
import SwiftUI

struct PagePlaceholderView: View {
    let pageNumber: Int

    var body: some View {
        VStack(spacing: ReadingStyle.placeholderSpacing) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 19, weight: .regular))
                .foregroundStyle(ReadingStyle.error)
                .frame(width: ReadingStyle.iconSize, height: ReadingStyle.iconSize)
                .accessibilityHidden(true)
            Text("Page \(pageNumber) can't be shown")
                .font(.subheadline)
                .foregroundStyle(ReadingStyle.inkSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ReadingStyle.elevated)
        .overlay(Rectangle().strokeBorder(ReadingStyle.hairline, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}
