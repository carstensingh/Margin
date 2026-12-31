// Frame 11: Settings with the Appearance, Reading, Library and About groups.
import SwiftUI

struct SettingsView: View {
    @State private var model: SettingsViewModel

    init(model: SettingsViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppStyle.Spacing.x22) {
                group("Appearance") {
                    choiceRow(.appearance)
                    choiceRow(.readingFont)
                    choiceRow(.textSize, isLast: true)
                }
                group("Reading") {
                    choiceRow(.defaultView)
                    choiceRow(.openPapersAt)
                    choiceRow(.scannedPDFs, isLast: true)
                }
                group("Library") {
                    choiceRow(.importShelf)
                    ListRow(label: "Manage shelves", isLast: true, action: model.showManageShelves) {
                        RowValue(text: model.manageShelvesValue, showsChevron: true)
                    }
                }
                group("About") {
                    ListRow(label: "Version") {
                        RowValue(text: model.version)
                    }
                    ListRow(label: "Privacy", isLast: true, action: model.showPrivacy) {
                        RowValue(text: nil, showsChevron: true)
                    }
                }
            }
            .padding(.horizontal, AppStyle.Spacing.contentGutter)
            .padding(.top, AppStyle.Spacing.x12)
            .padding(.bottom, AppStyle.Spacing.x24)
        }
        .background(AppStyle.page)
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await model.observe()
        }
    }

    private func group<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: AppStyle.Spacing.x8) {
            Text(title)
                .font(AppStyle.font(.footnote))
                .foregroundStyle(AppStyle.inkSecondary)
                .accessibilityAddTraits(.isHeader)
            ListCard(content: rows)
        }
    }

    private func choiceRow(_ kind: SettingsChoiceKind, isLast: Bool = false) -> some View {
        ListRow(label: kind.title, isLast: isLast, action: { model.showChoice(kind) }) {
            RowValue(text: model.value(for: kind), showsChevron: true)
        }
    }
}
