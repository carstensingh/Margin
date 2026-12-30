// The Shelves group from frame 03: multi-select shelf chips and the New shelf chip.
import SwiftUI

struct ShelfChipGroup: View {
    @Bindable var model: ShelfSelectionModel

    var body: some View {
        ChipFlowLayout {
            ForEach(model.shelves) { shelf in
                ShelfChip(title: shelf.name, isOn: model.isSelected(shelf)) {
                    model.toggle(shelf)
                }
            }
            NewShelfChip(action: model.beginNewShelf)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task {
            await model.load()
        }
        .newShelfAlert(isPresented: $model.isNamingShelf, name: $model.newShelfName, canAdd: model.canAddShelf) {
            await model.addShelf()
        }
    }
}

extension View {
    func newShelfAlert(
        isPresented: Binding<Bool>,
        name: Binding<String>,
        canAdd: Bool,
        add: @escaping @MainActor () async -> Void
    ) -> some View {
        alert("New shelf", isPresented: isPresented) {
            TextField("Name", text: name)
            Button("Cancel", role: .cancel) {}
            Button("Add") {
                Task { await add() }
            }
            .disabled(!canAdd)
        }
    }

    func renameShelfAlert(
        isPresented: Binding<Bool>,
        name: Binding<String>,
        canSave: Bool,
        save: @escaping @MainActor () async -> Void
    ) -> some View {
        alert("Rename shelf", isPresented: isPresented) {
            TextField("Name", text: name)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                Task { await save() }
            }
            .disabled(!canSave)
        }
    }
}
