// Frames 01 and 01b: Library title, glass buttons, Continue reading card, shelf rows or empty state.
import SwiftUI

struct LibraryView: View {
    @State private var model: LibraryViewModel

    init(model: LibraryViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                if model.isLoaded {
                    if model.hasPapers {
                        shelves
                    } else {
                        LibraryEmptyState(importFiles: model.startImport)
                            .padding(.top, 194)
                    }
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(AppStyle.page)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await model.observe()
        }
    }

    private var header: some View {
        HStack(spacing: AppStyle.Spacing.x8) {
            Text("Library")
                .font(AppStyle.font(.largeTitle))
                .foregroundStyle(AppStyle.inkPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            GlassButton(symbol: "gearshape", label: "Settings", action: model.showSettings)
            GlassButton(symbol: "plus", label: "Import", action: model.startImport)
        }
        .frame(height: AppStyle.Size.glassButton)
        .padding(.leading, AppStyle.Spacing.contentGutter)
        .padding(.trailing, AppStyle.Spacing.screenGutter)
        .padding(.top, AppStyle.Spacing.x8)
    }

    private var shelves: some View {
        VStack(spacing: 0) {
            if let paper = model.continueReading {
                Button {
                    model.open(paper)
                } label: {
                    ContinueReadingCard(paper: paper)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, AppStyle.Spacing.screenGutter)
                .padding(.top, AppStyle.Spacing.x14)
            }
            LazyVStack(spacing: AppStyle.Spacing.x22) {
                ForEach(model.sections) { section in
                    ShelfRowView(section: section, model: model)
                }
            }
            .padding(.top, AppStyle.Spacing.x20)
            .padding(.bottom, AppStyle.Spacing.x32)
        }
    }
}
