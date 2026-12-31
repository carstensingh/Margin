// Reader screen: the active reading view under the glass chrome, with the controls sheet.
import SwiftUI

struct ReaderView: View {
    @Bindable var model: ReaderViewModel
    let scenes: ReaderScenes

    @State private var bottomInset: CGFloat = 0

    var body: some View {
        ZStack {
            backdrop.ignoresSafeArea()
            if let view = model.readingView {
                view.id(model.viewToken)
            }
        }
        .ignoresSafeArea(.keyboard)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomInset = $0 }
        .onAppear { Task { await model.reloadHighlights() } }
        .onChange(of: model.showsHighlights) { _, shown in
            if !shown { Task { await model.reloadHighlights() } }
        }
        .overlay(alignment: .top) { topChrome }
        .overlay(alignment: .bottom) { toolbar }
        .overlay { menu }
        .overlay { popup }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $model.showsControls) {
            ReaderControlsSheet(model: model, bottomInset: bottomInset)
        }
        .sheet(isPresented: $model.showsOutline) {
            if let paper = model.paper {
                scenes.outline(paper, model.position.anchor) { model.jump(toSection: $0) }
            }
        }
        .sheet(isPresented: $model.showsFigures) {
            FiguresSheet(entries: model.figureEntries, thumbnail: { await model.thumbnail(of: $0) }) { model.openFigure($0) }
        }
        .sheet(item: $model.note) { note in
            HighlightNoteSheet(model: note)
        }
        .navigationDestination(isPresented: $model.showsHighlights) {
            if let paper = model.paper {
                scenes.highlights(paper.id)
            }
        }
        .alert(model.failure?.title ?? "", isPresented: failureShown) {
            Button("OK") { model.dismissFailure() }
        }
        .alert(model.notice?.title ?? "", isPresented: noticeShown) {
            Button("OK") { model.dismissNotice() }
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

    private var noticeShown: Binding<Bool> {
        Binding(get: { model.notice != nil }, set: { shown in
            if !shown { model.dismissNotice() }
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
                    label: model.bookmark == nil ? "Place bookmark" : "Move bookmark here",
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

    static let chromeBottom: CGFloat = 112

    private var menu: some View {
        GeometryReader { proxy in
            if let selection = model.selection {
                let size = HighlightMenu.size
                let above = selection.frame.minY - selection.gapAbove - size.height / 2
                let below = selection.frame.maxY + selection.gapBelow + size.height / 2
                HighlightMenu(
                    onColor: { color in Task { await model.highlightSelection(color) } },
                    onNote: { Task { await model.noteSelection() } },
                    onCopy: { model.copySelection() }
                )
                .fixedSize()
                .position(
                    x: proxy.size.width / 2,
                    y: above - size.height / 2 > ReaderView.chromeBottom + 12 ? above : below
                )
            }
        }
        .ignoresSafeArea()
    }

    @ViewBuilder private var popup: some View {
        if let shown = model.popup {
            ReferencePopupView(
                popup: shown,
                face: model.readingFace,
                load: { await model.popupImage() },
                onClose: { model.closePopup() },
                onGo: { model.goToReference() }
            )
        }
    }

    private var toolbar: some View {
        ReaderToolbar(
            outlineEnabled: model.outlineEnabled,
            figuresEnabled: model.figuresEnabled,
            onLibrary: { model.leave() },
            onOutline: { model.showsOutline = true },
            onBookmark: { model.jumpToBookmark() },
            onHighlights: { model.showHighlights() },
            onFigures: { model.showFigures() },
            onReading: { model.showsControls = true }
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
}
