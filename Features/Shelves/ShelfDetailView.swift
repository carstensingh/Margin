// Frame 02: Shelf detail with the filter and sort bar and Paper List Rows.
import SwiftUI

struct ShelfDetailView: View {
    @State private var model: ShelfDetailViewModel

    init(model: ShelfDetailViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        VStack(spacing: 0) {
            filterSortBar
            List {
                ForEach(model.papers) { paper in
                    Button {
                        model.open(paper)
                    } label: {
                        PaperListRow(paper: paper)
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets(top: 0, leading: AppStyle.Spacing.screenGutter, bottom: 0, trailing: AppStyle.Spacing.screenGutter))
                    .listRowSeparator(.hidden)
                    .listRowBackground(AppStyle.page)
                    .swipeActions(edge: .trailing) {
                        if model.canManage {
                            Button("Remove from shelf", role: .destructive) {
                                Task { await model.removeFromShelf(paper) }
                            }
                            .tint(AppStyle.error)
                        }
                        Button("Move") { model.move(paper) }
                            .tint(AppStyle.accent)
                    }
                    .contextMenu {
                        Button("Paper info") { model.showInfo(paper) }
                        Button("Move to shelf") { model.move(paper) }
                        Button("Remove", role: .destructive) { model.remove(paper) }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
        .background(AppStyle.page)
        .navigationTitle(model.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if model.canManage {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Rename", action: model.beginRename)
                        Button("Reorder", action: model.reorderShelves)
                        Button("Delete shelf", role: .destructive, action: model.deleteShelf)
                    } label: {
                        Image(systemName: "ellipsis")
                            .foregroundStyle(AppStyle.inkPrimary)
                    }
                    .accessibilityLabel("Shelf")
                }
            }
        }
        .renameShelfAlert(isPresented: $model.isRenaming, name: $model.renameText, canSave: model.canRename) {
            await model.rename()
        }
        .task {
            await model.observe()
        }
    }

    private var filterSortBar: some View {
        HStack(spacing: AppStyle.Spacing.x8) {
            ShelfChip(title: "Unread", isOn: model.choice.unreadOnly, action: model.toggleUnread)
            ShelfChip(title: "Highlighted", isOn: model.choice.highlightedOnly, action: model.toggleHighlighted)
            Spacer(minLength: 0)
            Menu {
                ForEach(ShelfSort.allCases, id: \.self) { sort in
                    Button {
                        model.pick(sort)
                    } label: {
                        if model.choice.sort == sort {
                            Label(sort.title, systemImage: "checkmark")
                        } else {
                            Text(sort.title)
                        }
                    }
                }
            } label: {
                HStack(spacing: AppStyle.Spacing.x4) {
                    Text(model.choice.sort.title)
                        .font(AppStyle.font(.subheadline))
                    Image(systemName: "chevron.down")
                        .font(AppStyle.font(.caption).weight(.semibold))
                        .frame(width: AppStyle.Size.smallIcon, height: AppStyle.Size.smallIcon)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(AppStyle.accent)
                .frame(height: AppStyle.Size.touchTarget)
                .contentShape(.rect)
            }
        }
        .frame(height: AppStyle.Size.touchTarget)
        .padding(.horizontal, AppStyle.Spacing.screenGutter)
        .padding(.top, AppStyle.Spacing.x4)
    }
}
