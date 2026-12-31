// Sheet that edits which shelves a paper sits on, using the Shelves chip group.
import Observation
import SwiftUI

@MainActor
@Observable
final class ShelfPickerModel: Identifiable {
    let paperID: PaperID
    let selection: ShelfSelectionModel
    @ObservationIgnored private let services: LibraryServices

    init(paper: PaperSnapshot, services: LibraryServices) {
        paperID = paper.id
        self.services = services
        selection = ShelfSelectionModel(services: services, selected: Set(paper.shelfIDs))
    }

    func save() async {
        do {
            await selection.load()
            try await services.repositories.papers.update(paperID, .shelves(selection.orderedSelection))
        } catch {
            services.record(error, "Shelves not saved")
        }
    }
}

struct ShelfPickerSheet: View {
    let model: ShelfPickerModel
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Shelves", confirmTitle: "Done", cancel: close) {
                Task {
                    await model.save()
                    close()
                }
            }
            ScrollView {
                ShelfChipGroup(model: model.selection)
                    .padding(.top, AppStyle.Spacing.x8)
                    .padding(.horizontal, AppStyle.Spacing.contentGutter)
                    .padding(.bottom, AppStyle.Spacing.x24)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .marginSheet(height: 229)
    }
}
