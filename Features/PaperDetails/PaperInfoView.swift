// Frames 04 and 04b: Paper info heading, actions, facts card, shelf chips and Remove from library.
import SwiftUI

struct PaperInfoView: View {
    @State private var model: PaperInfoViewModel

    init(model: PaperInfoViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        ScrollView {
            if let paper = model.paper {
                VStack(alignment: .leading, spacing: AppStyle.Spacing.x16) {
                    heading(paper)
                    HStack(spacing: AppStyle.Spacing.x12) {
                        Button("Open", action: model.open)
                            .buttonStyle(PrimaryButtonStyle())
                        Button(model.highlightsTitle, action: model.showHighlights)
                            .buttonStyle(SecondaryButtonStyle())
                    }
                    facts(paper)
                    shelves
                }
                .padding(.horizontal, AppStyle.Spacing.contentGutter)
                .padding(.top, AppStyle.Spacing.x12)
                .padding(.bottom, AppStyle.Spacing.x24)
            }
        }
        .background(AppStyle.page)
        .safeAreaInset(edge: .bottom) {
            Button(action: model.remove) {
                Text("Remove from library")
                    .font(AppStyle.font(.body))
                    .foregroundStyle(AppStyle.error)
                    .frame(maxWidth: .infinity)
                    .frame(height: AppStyle.Size.touchTarget)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.bottom, 21)
            .background(AppStyle.page)
        }
        .navigationTitle("Paper")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let url = model.fileURL {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: url) {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundStyle(AppStyle.inkPrimary)
                    }
                    .accessibilityLabel("Share")
                }
            }
        }
        .sheet(item: $model.editor) { editor in
            FieldEditorSheet(model: editor) {
                model.editor = nil
            } save: {
                await model.save(editor)
            }
        }
        .task {
            await model.observe()
        }
        .onDisappear {
            model.stop()
        }
    }

    private func heading(_ paper: PaperSnapshot) -> some View {
        VStack(alignment: .leading, spacing: AppStyle.Spacing.x8) {
            Text(paper.title)
                .font(AppStyle.font(.paperTitle))
                .lineSpacing(AppStyle.lineSpacing(.paperTitle))
                .foregroundStyle(AppStyle.inkPrimary)
                .accessibilityAddTraits(.isHeader)
            if model.showsFileName {
                Text(model.fileName)
                    .font(AppStyle.font(.body))
                    .foregroundStyle(AppStyle.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            SourceBadge(source: paper.metadataSource)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func facts(_ paper: PaperSnapshot) -> some View {
        ListCard {
            editableRow(.authors, value: model.authorsValue)
            editableRow(.journal, value: paper.journal)
            editableRow(.year, value: model.yearValue)
            doiRow(paper)
            if paper.hasBookmark {
                ListRow(label: "Bookmark", action: model.open) {
                    RowValue(text: nil, showsChevron: true)
                }
            }
            ListRow(label: "File") {
                RowValue(text: model.fileLine)
            }
            ListRow(label: "Added", isLast: !model.showsFindInformation) {
                RowValue(text: model.addedValue)
            }
            if model.showsFindInformation {
                findInformationRow
            }
        }
    }

    @ViewBuilder private var findInformationRow: some View {
        if model.isFindingInformation {
            ListRow(label: "", isLast: true) {
                ProgressView()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityLabel("Find Information from DOI")
        } else {
            ListRow(
                label: "Find Information from DOI",
                labelColor: AppStyle.accent,
                isLast: true,
                action: { model.startFindingInformation() }
            ) {
                EmptyView()
            }
            .disabled(!model.canFindInformation)
            .opacity(model.canFindInformation ? 1 : 0.6)
        }
    }

    private func editableRow(_ field: PaperField, value: String?) -> some View {
        ListRow(label: field.title, action: { model.edit(field) }) {
            RowValue(
                text: value ?? "Add",
                color: value == nil ? AppStyle.accent : AppStyle.inkSecondary,
                showsChevron: true
            )
        }
    }

    @ViewBuilder private func doiRow(_ paper: PaperSnapshot) -> some View {
        if let doi = paper.doi {
            ListRow(label: PaperField.doi.title, action: { model.edit(.doi) }) {
                HStack(spacing: 6) {
                    Text(model.isDOICopied ? "Copied" : doi)
                        .font(AppStyle.font(.subheadline))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    RowIcon(
                        symbol: model.isDOICopied ? "checkmark" : "doc.on.doc",
                        color: model.isDOICopied ? AppStyle.success : AppStyle.accent
                    )
                }
                .foregroundStyle(model.isDOICopied ? AppStyle.success : AppStyle.accent)
            }
            .overlay(alignment: .trailing) {
                Button {
                    model.copyDOI()
                } label: {
                    Color.clear
                        .frame(width: AppStyle.Size.touchTarget, height: AppStyle.Size.touchTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.trailing, AppStyle.Spacing.x16 - (AppStyle.Size.touchTarget - AppStyle.Size.icon) / 2)
                .accessibilityLabel("Copy DOI")
            }
        } else {
            editableRow(.doi, value: nil)
        }
    }

    private var shelves: some View {
        VStack(alignment: .leading, spacing: AppStyle.Spacing.x10) {
            HStack {
                Text("Shelves")
                    .font(AppStyle.font(.headline))
                    .foregroundStyle(AppStyle.inkPrimary)
                Spacer()
                Button(action: model.editShelves) {
                    Text("Edit")
                        .font(AppStyle.font(.body))
                        .foregroundStyle(AppStyle.accent)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if !model.shelves.isEmpty {
                ChipFlowLayout {
                    ForEach(model.shelves) { shelf in
                        ShelfChipLabel(title: shelf.name, isOn: true)
                    }
                }
            }
        }
    }
}
