// Component Source Badge: a small pill naming where a paper's details came from.
import SwiftUI

extension MetadataSource {
    var badgeTitle: String {
        switch self {
        case .crossref: "Crossref"
        case .pdfAttributes: "From PDF"
        case .fileName: "From file name"
        case .edited: "Edited"
        }
    }
}

struct SourceBadge: View {
    let source: MetadataSource

    var body: some View {
        Text(source.badgeTitle)
            .font(AppStyle.font(.caption))
            .foregroundStyle(AppStyle.inkSecondary)
            .lineLimit(1)
            .padding(.vertical, 3)
            .padding(.horizontal, AppStyle.Spacing.x8)
            .background(AppStyle.sunken, in: RoundedRectangle(cornerRadius: AppStyle.Radius.chip))
            .accessibilityLabel("Details source: \(source.badgeTitle)")
    }
}
