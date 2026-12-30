// Frame 11h: the Privacy statement in three paragraphs.
import SwiftUI

struct PrivacyView: View {
    private let paragraphs = [
        "Your papers stay on this device. Margin never uploads them.",
        "To look up a paper's details, Margin sends its DOI to Crossref. Nothing else is sent, to Crossref or to anyone else.",
        "Your device backups can include the papers you import."
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppStyle.Spacing.x16) {
                ForEach(paragraphs, id: \.self) { paragraph in
                    Text(paragraph)
                        .font(AppStyle.font(.body))
                        .lineSpacing(AppStyle.lineSpacing(.body))
                        .foregroundStyle(AppStyle.inkPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, AppStyle.Spacing.contentGutter)
            .padding(.top, AppStyle.Spacing.x16)
            .padding(.bottom, AppStyle.Spacing.x24)
        }
        .background(AppStyle.page)
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}
