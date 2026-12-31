// Frames 12 and 12b: Manage shelves card with rename, New shelf, swipe to delete and reorder.
import SwiftUI

struct ManageShelvesView: View {
    @State private var model: ManageShelvesViewModel

    init(model: ManageShelvesViewModel) {
        _model = State(initialValue: model)
    }

    private var rowCount: Int {
        model.shelves.count + (model.isReordering ? 0 : 1)
    }

    var body: some View {
        ScrollView {
            List {
                ForEach(model.shelves) { shelf in
                    row(
                        shelf.name,
                        color: AppStyle.inkPrimary,
                        showsChevron: !model.isReordering,
                        isLast: model.isReordering && shelf.id == model.shelves.last?.id
                    ) {
                        model.beginRename(shelf)
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Delete", role: .destructive) { model.delete(shelf) }
                            .tint(AppStyle.error)
                    }
                }
                .onMove { source, destination in
                    Task { await model.move(from: source, to: destination) }
                }
                if !model.isReordering {
                    row("New shelf", color: AppStyle.accent, showsChevron: false, isLast: true, action: model.beginNewShelf)
                        .moveDisabled(true)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            .environment(\.defaultMinListRowHeight, AppStyle.Size.listRowHeight)
            .environment(\.editMode, .constant(model.isReordering ? .active : .inactive))
            .frame(height: CGFloat(rowCount) * AppStyle.Size.listRowHeight)
            .background(AppStyle.elevated)
            .clipShape(RoundedRectangle(cornerRadius: AppStyle.Radius.card))
            .overlay {
                RoundedRectangle(cornerRadius: AppStyle.Radius.card)
                    .strokeBorder(AppStyle.lineHairline, lineWidth: 1)
            }
            .padding(.horizontal, AppStyle.Spacing.contentGutter)
            .padding(.top, AppStyle.Spacing.x12)
            .padding(.bottom, AppStyle.Spacing.x24)
        }
        .background(AppStyle.page)
        .navigationTitle("Manage shelves")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: model.toggleReordering) {
                    Text(model.isReordering ? "Done" : "Edit")
                        .font(AppStyle.font(model.isReordering ? .headline : .body))
                        .foregroundStyle(AppStyle.accent)
                }
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .renameShelfAlert(isPresented: $model.isRenaming, name: $model.nameText, canSave: model.canRename) {
            await model.rename()
        }
        .newShelfAlert(isPresented: $model.isNamingShelf, name: $model.nameText, canAdd: model.canAdd) {
            await model.addShelf()
        }
        .task {
            await model.observe()
        }
    }

    private func row(_ label: String, color: Color, showsChevron: Bool, isLast: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: AppStyle.Spacing.x12) {
                Text(label)
                    .font(AppStyle.font(.body))
                    .foregroundStyle(color)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if showsChevron {
                    RowChevron(color: AppStyle.accent)
                }
            }
            .frame(height: AppStyle.Size.listRowHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!model.isReordering)
        .listRowInsets(EdgeInsets(top: 0, leading: AppStyle.Spacing.x16, bottom: 0, trailing: AppStyle.Spacing.x16))
        .listRowSeparator(.hidden)
        .listRowBackground(
            AppStyle.elevated.overlay(alignment: .bottom) {
                Rectangle()
                    .fill(isLast ? Color.clear : AppStyle.lineHairline)
                    .frame(height: 1)
            }
        )
    }
}
