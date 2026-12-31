// Frame 04d: sheet that edits one Paper info field, with Cancel and Save.
import SwiftUI

struct FieldEditorSheet: View {
    @Bindable var model: FieldEditorModel
    let cancel: () -> Void
    let save: @MainActor () async -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: model.field.title, confirmTitle: "Save", canConfirm: model.canSave, cancel: cancel) {
                Task { await save() }
            }
            field
                .font(AppStyle.font(.body))
                .foregroundStyle(AppStyle.inkPrimary)
                .focused($isFocused)
                .padding(.vertical, AppStyle.Spacing.x12)
                .padding(.horizontal, AppStyle.Spacing.x14)
                .background(AppStyle.elevated, in: RoundedRectangle(cornerRadius: AppStyle.Radius.card))
                .overlay {
                    RoundedRectangle(cornerRadius: AppStyle.Radius.card)
                        .strokeBorder(AppStyle.accent, lineWidth: 1.5)
                }
                .padding(.top, AppStyle.Spacing.x8)
                .padding(.horizontal, AppStyle.Spacing.contentGutter)
            Spacer(minLength: 0)
        }
        .marginSheet(height: 221)
        .onAppear {
            isFocused = true
        }
    }

    @ViewBuilder private var field: some View {
        switch model.field {
        case .authors:
            TextField("", text: $model.text, axis: .vertical)
                .lineSpacing(2)
                .lineLimit(3...5)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
        case .journal:
            TextField("", text: $model.text)
                .textInputAutocapitalization(.words)
        case .year:
            TextField("", text: $model.text)
                .keyboardType(.numberPad)
        case .doi:
            TextField("", text: $model.text)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }
}
