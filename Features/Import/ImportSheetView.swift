// Frame 03: the Import sheet with source row, Details fields, shelf chips and Add to library.
import SwiftUI

struct ImportSheetView: View {
    @Bindable var model: ImportSheetViewModel

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Import paper", confirmTitle: "Add", canConfirm: !model.isAdding, cancel: cancel, confirm: add)
            ScrollView {
                VStack(alignment: .leading, spacing: AppStyle.Spacing.x20) {
                    sourceRow
                    details
                    VStack(alignment: .leading, spacing: AppStyle.Spacing.x10) {
                        heading("Shelves")
                        ShelfChipGroup(model: model.shelves)
                    }
                    Button("Add to library", action: add)
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(model.isAdding)
                        .padding(.top, AppStyle.Spacing.x8)
                }
                .padding(.top, AppStyle.Spacing.x8)
                .padding(.horizontal, AppStyle.Spacing.contentGutter)
                .padding(.bottom, AppStyle.Spacing.x24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .marginSheet(height: 685)
        .interactiveDismissDisabled(model.isAdding)
    }

    private var sourceRow: some View {
        HStack(spacing: AppStyle.Spacing.x12) {
            Image(systemName: "doc")
                .font(.system(size: AppStyle.Size.smallIcon, weight: .regular))
                .foregroundStyle(AppStyle.inkPrimary)
                .frame(width: AppStyle.Size.icon, height: AppStyle.Size.icon)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.facts.fileName)
                    .font(AppStyle.font(.headline))
                    .foregroundStyle(AppStyle.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(model.sourceLine)
                    .font(AppStyle.font(.footnote))
                    .foregroundStyle(AppStyle.inkSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, AppStyle.Spacing.x12)
        .frame(height: 68)
        .background(AppStyle.page, in: RoundedRectangle(cornerRadius: AppStyle.Radius.card))
        .overlay {
            RoundedRectangle(cornerRadius: AppStyle.Radius.card)
                .strokeBorder(AppStyle.lineHairline, lineWidth: 1)
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: AppStyle.Spacing.x8) {
            heading("Details")
            VStack(spacing: 0) {
                field("Title", text: $model.title, axis: .vertical)
                divider
                field("Authors", text: $model.authors, axis: .vertical)
                divider
                HStack(alignment: .top, spacing: AppStyle.Spacing.x16) {
                    field("Year", text: $model.year, axis: .horizontal)
                        .keyboardType(.numberPad)
                        .frame(width: 70)
                    field("DOI", text: $model.doi, axis: .horizontal)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .padding(.horizontal, AppStyle.Spacing.x14)
            .background(AppStyle.page, in: RoundedRectangle(cornerRadius: AppStyle.Radius.card))
            .overlay {
                RoundedRectangle(cornerRadius: AppStyle.Radius.card)
                    .strokeBorder(AppStyle.lineHairline, lineWidth: 1)
            }
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(AppStyle.lineHairline)
            .frame(height: 1)
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(AppStyle.font(.headline))
            .foregroundStyle(AppStyle.inkPrimary)
    }

    private func field(_ label: String, text: Binding<String>, axis: Axis) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(AppStyle.font(.caption))
                .foregroundStyle(AppStyle.inkTertiary)
                .frame(height: AppStyle.TextStyle.caption.lineHeight)
            TextField("", text: text, prompt: Text("Add").foregroundStyle(AppStyle.accent), axis: axis)
                .font(AppStyle.font(.body))
                .foregroundStyle(AppStyle.inkPrimary)
                .lineSpacing(AppStyle.lineSpacing(.body))
                .lineLimit(axis == .vertical ? 1...4 : 1...1)
                .frame(minHeight: AppStyle.TextStyle.body.lineHeight)
                .accessibilityLabel(label)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, AppStyle.Spacing.x10)
    }

    private func add() {
        Task { await model.confirm() }
    }

    private func cancel() {
        Task { await model.cancel() }
    }
}
