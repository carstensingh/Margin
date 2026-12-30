// Frame 01b empty state: drawn empty shelf, heading and the Import from Files button.
import SwiftUI

struct LibraryEmptyState: View {
    let importFiles: () -> Void

    var body: some View {
        VStack(spacing: AppStyle.Spacing.x12) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(AppStyle.lineStrong)
                    .frame(width: 160, height: 3)
                    .offset(x: 0, y: 56)
                Rectangle()
                    .fill(AppStyle.lineStrong)
                    .frame(width: 3, height: 38)
                    .offset(x: 0, y: 20)
                Rectangle()
                    .fill(AppStyle.lineStrong)
                    .frame(width: 3, height: 38)
                    .offset(x: 157, y: 20)
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(AppStyle.lineStrong, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    .frame(width: 34, height: 46)
                    .offset(x: 60, y: 10)
            }
            .frame(width: 160, height: 64, alignment: .topLeading)
            .accessibilityHidden(true)
            Text("No papers yet")
                .font(AppStyle.font(.shelfTitle))
                .foregroundStyle(AppStyle.inkPrimary)
            Color.clear.frame(height: AppStyle.Spacing.x8)
            Button("Import from Files", action: importFiles)
                .buttonStyle(PrimaryButtonStyle(width: AppStyle.Size.primaryButton.width))
        }
        .frame(maxWidth: .infinity)
    }
}
