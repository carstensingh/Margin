// Note sheet of frames 08b and 08c: quote, color row, section field, note field and Remove highlight.
import SwiftUI

struct HighlightNoteSheet: View {
    @Bindable var model: HighlightNoteViewModel

    private enum Field: Hashable {
        case section
        case note
    }

    private static let resting = PresentationDetent.height(628)

    @State private var detent = HighlightNoteSheet.resting
    @FocusState private var focus: Field?
    @ScaledMetric(relativeTo: .callout) private var quoteLine = AppStyle.TextStyle.quote.lineHeight

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                content
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
        }
        .presentationDetents([Self.resting, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(AppStyle.Radius.sheetTop)
        .presentationBackground(AppStyle.elevated)
        .onChange(of: focus) { _, field in
            detent = field == nil ? Self.resting : .large
        }
        .alert(model.failure?.title ?? "", isPresented: failureShown) {
            Button("OK") { model.dismissFailure() }
        }
    }

    private var failureShown: Binding<Bool> {
        Binding(get: { model.failure != nil }, set: { shown in
            if !shown { model.dismissFailure() }
        })
    }

    private var header: some View {
        ZStack {
            Text("Highlight")
                .font(AppStyle.font(.headline))
                .foregroundStyle(AppStyle.inkPrimary)
            HStack {
                Button {
                    model.cancel()
                } label: {
                    Text("Cancel")
                        .font(AppStyle.font(.body))
                        .foregroundStyle(AppStyle.accent)
                        .frame(height: AppStyle.Size.touchTarget)
                        .contentShape(.rect)
                }
                Spacer()
                Button {
                    Task { await model.save() }
                } label: {
                    Text("Save")
                        .font(AppStyle.font(.headline))
                        .foregroundStyle(AppStyle.accent)
                        .frame(height: AppStyle.Size.touchTarget)
                        .contentShape(.rect)
                }
            }
            .buttonStyle(.plain)
        }
        .frame(height: 34)
        .padding(.top, 20)
        .padding(.horizontal, AppStyle.Spacing.contentGutter)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: AppStyle.Spacing.x16) {
            HStack(alignment: .top, spacing: AppStyle.Spacing.x12) {
                HighlightChip(color: model.color)
                Text(model.quote)
                    .font(AppStyle.font(.quote))
                    .lineHeight(.exact(points: quoteLine))
                    .foregroundStyle(AppStyle.inkPrimary)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            colorRow
            field("Section", height: 62, isFocused: focus == .section) {
                HStack {
                    TextField("", text: $model.section)
                        .focused($focus, equals: .section)
                        .submitLabel(.done)
                    Text(model.pageLabel)
                        .font(AppStyle.font(.subheadline))
                        .foregroundStyle(AppStyle.inkSecondary)
                }
            }
            .accessibilityLabel("Section")
            field("Note", height: 110, isFocused: focus == .note) {
                TextField("", text: $model.note, axis: .vertical)
                    .focused($focus, equals: .note)
                    .lineLimit(1...8)
            }
            .onTapGesture { focus = .note }
            .accessibilityLabel("Note")
            Button {
                Task { await model.remove() }
            } label: {
                Text("Remove highlight")
                    .font(AppStyle.font(.body))
                    .foregroundStyle(AppStyle.error)
                    .frame(maxWidth: .infinity)
                    .frame(height: AppStyle.Size.touchTarget)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, AppStyle.Spacing.x8)
        .padding(.horizontal, AppStyle.Spacing.contentGutter)
        .padding(.bottom, AppStyle.Spacing.x24)
    }

    private var colorRow: some View {
        HStack(spacing: AppStyle.Spacing.x12) {
            Text("Color")
                .font(AppStyle.font(.subheadline))
                .foregroundStyle(AppStyle.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(HighlightColor.allCases, id: \.self) { color in
                Button {
                    model.color = color
                } label: {
                    HighlightChip(color: color, isSelected: model.color == color)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(height: AppStyle.Size.touchTarget)
    }

    private func field(_ label: String, height: CGFloat, isFocused: Bool, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(AppStyle.font(.caption))
                .foregroundStyle(AppStyle.inkTertiary)
            content()
                .font(AppStyle.font(.body))
                .foregroundStyle(AppStyle.inkPrimary)
                .tint(AppStyle.accent)
        }
        .padding(.vertical, 11)
        .padding(.horizontal, 15)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
        .contentShape(.rect)
        .background(AppStyle.page, in: .rect(cornerRadius: AppStyle.Radius.card))
        .overlay {
            RoundedRectangle(cornerRadius: AppStyle.Radius.card)
                .strokeBorder(isFocused ? AppStyle.accent : AppStyle.lineHairline, lineWidth: isFocused ? 1.5 : 1)
        }
    }
}
