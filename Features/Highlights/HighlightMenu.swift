// Floating glass menu over a text selection: four highlight chips, Note and Copy, as in frame 08.
import SwiftUI

struct HighlightMenu: View {
    static let size = CGSize(width: 319, height: 56)

    let onColor: (HighlightColor) -> Void
    let onNote: () -> Void
    let onCopy: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ForEach(HighlightColor.allCases, id: \.self) { color in
                Button {
                    onColor(color)
                } label: {
                    HighlightChipTarget(color: color)
                }
                .buttonStyle(.plain)
            }
            divider
            action("Note", onNote)
            divider
            action("Copy", onCopy)
        }
        .padding(.horizontal, AppStyle.Spacing.x12)
        .frame(height: Self.size.height)
        .glassEffect(.regular, in: .capsule)
    }

    private var divider: some View {
        AppStyle.lineStrong.frame(width: 1, height: 24)
    }

    private func action(_ title: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title)
                .font(AppStyle.font(.headline))
                .foregroundStyle(AppStyle.inkPrimary)
                .frame(height: AppStyle.Size.touchTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
