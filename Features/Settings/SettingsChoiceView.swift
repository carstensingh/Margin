// Frames 11a to 11g: one card of choices for a Settings row, checkmark on the chosen one.
import SwiftUI

struct SettingsChoiceView: View {
    let kind: SettingsChoiceKind
    @State private var model: SettingsViewModel

    init(kind: SettingsChoiceKind, model: SettingsViewModel) {
        self.kind = kind
        _model = State(initialValue: model)
    }

    var body: some View {
        let options = model.options(for: kind)
        ScrollView {
            ListCard {
                ForEach(options) { option in
                    ListRow(label: option.title, isLast: option.id == options.last?.id, action: { model.select(option, for: kind) }) {
                        if option.isSelected {
                            RowIcon(symbol: "checkmark", color: AppStyle.accent)
                        }
                    }
                    .accessibilityAddTraits(option.isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, AppStyle.Spacing.contentGutter)
            .padding(.top, AppStyle.Spacing.x12)
            .padding(.bottom, AppStyle.Spacing.x24)
        }
        .background(AppStyle.page)
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await model.observe()
        }
    }
}
