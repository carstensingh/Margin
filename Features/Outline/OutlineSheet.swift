// Frame 13 Outline: sheet listing a paper's sections, the current one in accent, tap to jump.
import SwiftUI

struct OutlineSheet: View {
    @State private var model: OutlineSheetViewModel
    @Environment(\.dismiss) private var dismiss

    init(model: OutlineSheetViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.entries) { entry in
                            row(entry)
                                .id(entry.id)
                        }
                    }
                    .padding(.top, AppStyle.Spacing.x8)
                    .padding(.horizontal, 21)
                }
                .onChange(of: model.isLoaded) {
                    if let current = model.currentID {
                        proxy.scrollTo(current, anchor: .center)
                    }
                }
            }
        }
        .marginSheet(height: 448)
        .task {
            await model.load()
        }
    }

    private var header: some View {
        HStack {
            Text("Outline")
                .font(AppStyle.font(.title3))
                .foregroundStyle(AppStyle.inkPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                dismiss()
            } label: {
                Text("Done")
                    .font(AppStyle.font(.headline))
                    .foregroundStyle(AppStyle.accent)
                    .frame(height: AppStyle.Size.touchTarget)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .frame(height: 52)
        .padding(.top, 21)
        .padding(.bottom, AppStyle.Spacing.x4)
        .padding(.horizontal, 21)
    }

    private func row(_ entry: OutlineEntry) -> some View {
        let isCurrent = model.isCurrent(entry)
        return Button {
            model.select(entry)
            dismiss()
        } label: {
            HStack(spacing: AppStyle.Spacing.x12) {
                Text(entry.title)
                    .font(AppStyle.font(.body))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.leading, entry.level > 0 ? AppStyle.Spacing.x20 : 0)
                Spacer(minLength: 0)
                Text(model.pageLabel(entry))
                    .font(AppStyle.font(.subheadline))
                    .foregroundStyle(isCurrent ? AppStyle.accent : AppStyle.inkSecondary)
            }
            .fontWeight(isCurrent ? .semibold : .regular)
            .foregroundStyle(isCurrent ? AppStyle.accent : AppStyle.inkPrimary)
            .frame(height: AppStyle.Size.listRowHeight)
            .overlay(alignment: .bottom) {
                if !model.isLast(entry) {
                    Rectangle()
                        .fill(AppStyle.lineHairline)
                        .frame(height: 1)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(entry.title), page \(model.pageLabel(entry))")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}
