// Reader screen: the active reading view under the glass chrome, with the controls sheet.
import SwiftUI

struct ReaderView: View {
    @Bindable var model: ReaderViewModel

    var body: some View {
        ZStack {
            backdrop.ignoresSafeArea()
            if let view = model.readingView {
                view.id(model.viewToken)
            }
        }
        .overlay(alignment: .top) { topChrome }
        .overlay(alignment: .bottom) { toolbar }
        .overlay { menu }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $model.showsControls) {
            ReaderControlsSheet(model: model)
        }
        .sheet(item: $model.note) { note in
            HighlightNoteSheet(model: note)
        }
        .navigationDestination(isPresented: $model.showsHighlights) {
            if let list = model.highlightsList {
                HighlightsListView(model: list)
            }
        }
        .alert(model.failure?.title ?? "", isPresented: failureShown) {
            Button("OK") { model.dismissFailure() }
        }
        .task { await model.open() }
        .task { await model.observeHighlights() }
    }

    private var backdrop: Color {
        model.mode == .column ? ReadingStyle.sunken : ReadingStyle.page
    }

    private var failureShown: Binding<Bool> {
        Binding(get: { model.failure != nil }, set: { shown in
            if !shown { model.dismissFailure() }
        })
    }

    private var topChrome: some View {
        ZStack {
            HStack {
                ReaderGlassButton(symbol: "chevron.left", label: "Back") {
                    model.leave()
                }
                Spacer()
                ReaderGlassButton(
                    symbol: model.bookmark == nil ? "bookmark" : "bookmark.fill",
                    label: "Bookmark",
                    tint: model.bookmark == nil ? ReadingStyle.inkPrimary : ReadingStyle.accent
                ) {
                    Task { await model.placeBookmark() }
                }
            }
            if model.showsJumpBack {
                ReaderJumpBackPill(label: model.jumpBackLabel) {
                    model.returnFromJump()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private var menu: some View {
        GeometryReader { proxy in
            if let selection = model.selection {
                let size = HighlightMenu.size
                let above = selection.frame.minY - 4 - size.height / 2
                let below = selection.frame.maxY + 20 + size.height / 2
                let half = size.width / 2 + AppStyle.Spacing.screenGutter
                HighlightMenu(
                    onColor: { color in Task { await model.highlightSelection(color) } },
                    onNote: { Task { await model.noteSelection() } },
                    onCopy: { model.copySelection() }
                )
                .fixedSize()
                .position(
                    x: min(max(selection.frame.midX, half), max(proxy.size.width - half, half)),
                    y: above - size.height / 2 > proxy.safeAreaInsets.top + ReadingStyle.pillHeight + 12 ? above : below
                )
            }
        }
        .ignoresSafeArea()
    }

    private var toolbar: some View {
        ReaderToolbar(
            onLibrary: { model.leave() },
            onBookmark: { model.jumpToBookmark() },
            onHighlights: { model.showHighlights() },
            onFigures: {},
            onReading: { model.showsControls = true }
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
}
