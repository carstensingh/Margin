// Highlights list of frame 10: paper title, color filter and rows with chip, quote, note and place.
import SwiftUI

struct HighlightsListView: View {
    @Bindable var model: HighlightsViewModel

    @ScaledMetric(relativeTo: .callout) private var quoteLine = AppStyle.TextStyle.quote.lineHeight
    @ScaledMetric(relativeTo: .subheadline) private var noteLine: CGFloat = 20
    @ScaledMetric(relativeTo: .footnote) private var metaLine: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            bar
            Text(model.title)
                .font(AppStyle.font(.footnote))
                .lineHeight(.exact(points: metaLine))
                .foregroundStyle(AppStyle.inkTertiary)
                .lineLimit(1)
                .padding(.top, 10)
                .padding(.horizontal, AppStyle.Spacing.contentGutter)
            filters
                .padding(.top, 10)
                .padding(.horizontal, AppStyle.Spacing.contentGutter)
            list
                .padding(.top, AppStyle.Spacing.x8)
        }
        .background(AppStyle.page.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .alert(model.failure?.title ?? "", isPresented: failureShown) {
            Button("OK") { model.dismissFailure() }
        }
        .task { await model.observe() }
    }

    private var failureShown: Binding<Bool> {
        Binding(get: { model.failure != nil }, set: { shown in
            if !shown { model.dismissFailure() }
        })
    }

    private var bar: some View {
        ZStack {
            Text("Highlights")
                .font(AppStyle.font(.headline))
                .foregroundStyle(AppStyle.inkPrimary)
                .accessibilityAddTraits(.isHeader)
            HStack {
                GlassButton(symbol: "chevron.left", label: "Back") {
                    model.leave()
                }
                Spacer()
                Menu {
                    Button("Copy all as text", systemImage: "doc.on.doc") {
                        model.copyAll()
                    }
                } label: {
                    GlassIcon(symbol: "ellipsis")
                }
                .accessibilityLabel("More")
            }
        }
        .frame(height: 56)
        .padding(.horizontal, AppStyle.Spacing.screenGutter)
    }

    private var filters: some View {
        HStack(spacing: 10) {
            ShelfChip(title: "All", isOn: model.filter == nil) {
                model.choose(nil)
            }
            ForEach(HighlightColor.allCases, id: \.self) { color in
                Button {
                    model.choose(color)
                } label: {
                    HighlightChipTarget(color: color, isSelected: model.filter == color)
                }
            }
            Spacer(minLength: 0)
        }
        .buttonStyle(.plain)
        .frame(height: AppStyle.Size.touchTarget)
    }

    private var list: some View {
        List {
            ForEach(model.rows) { highlight in
                Button {
                    model.select(highlight)
                } label: {
                    row(highlight)
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets(top: 0, leading: AppStyle.Spacing.screenGutter, bottom: 0, trailing: AppStyle.Spacing.screenGutter))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .swipeActions(edge: .trailing) {
                    Button("Remove", role: .destructive) {
                        Task { await model.remove(highlight.id) }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 0)
    }

    private func row(_ highlight: HighlightSnapshot) -> some View {
        HStack(alignment: .top, spacing: AppStyle.Spacing.x12) {
            HighlightChip(color: highlight.color)
            VStack(alignment: .leading, spacing: 6) {
                Text(HighlightFormatting.quote(highlight))
                    .font(AppStyle.font(.quote))
                    .lineHeight(.exact(points: quoteLine))
                    .foregroundStyle(AppStyle.inkPrimary)
                if let note = highlight.note, !note.isEmpty {
                    Text(note)
                        .font(AppStyle.font(.subheadline))
                        .lineHeight(.exact(points: noteLine))
                        .foregroundStyle(AppStyle.inkSecondary)
                }
                Text(model.meta(highlight))
                    .font(AppStyle.font(.footnote))
                    .lineHeight(.exact(points: metaLine))
                    .foregroundStyle(AppStyle.inkTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) {
            AppStyle.lineHairline.frame(height: 1)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
