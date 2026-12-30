// View model of the reader: opens a paper, swaps reading strategies, keeps position, bookmark and jumps.
import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class ReaderViewModel {
    private(set) var readingView: AnyReadingView?
    private(set) var viewToken = 0
    private(set) var mode = ReadingMode.reflowed
    private(set) var position = ReadingPosition(pageIndex: 0, anchor: nil, mode: .reflowed) {
        didSet {
            guard paper != nil, position != oldValue else { return }
            lastPositions.save(position, for: paperID)
        }
    }
    private(set) var bookmark: BookmarkSnapshot?
    private(set) var bookmarkSection: String?
    private(set) var failure: UserMessage?
    private(set) var returnStack = ReadingPositionCaretaker()
    var showsControls = false
    var showsHighlights = false
    var note: HighlightNoteViewModel?
    private(set) var highlightsList: HighlightsViewModel?
    let appearance: ReadingAppearance
    let highlighting: ReadingHighlights

    @ObservationIgnored private let paperID: PaperID
    @ObservationIgnored private let papers: any PaperRepository
    @ObservationIgnored private let bookmarks: any BookmarkRepository
    @ObservationIgnored private let files: any PaperFileStoring
    @ObservationIgnored private let pages: any PageCounting
    @ObservationIgnored private let factory: any ReadingViewStrategyFactory
    @ObservationIgnored private let sections: any BookmarkSectionFinding
    @ObservationIgnored private let preferences: any ReaderPreferenceStoring
    @ObservationIgnored private let lastPositions: any LastPositionStoring
    @ObservationIgnored private let highlights: (any HighlightRepository)?
    @ObservationIgnored private let highlightSections: (any HighlightSectionFinding)?
    @ObservationIgnored private let colors: any HighlightColorRemembering
    @ObservationIgnored private let startAnchor: TextAnchor?
    @ObservationIgnored private let copy: @MainActor (String) -> Void
    @ObservationIgnored private let close: @MainActor () -> Void
    @ObservationIgnored private var strategy: (any ReadingViewStrategy)?
    @ObservationIgnored private var paper: PaperHandle?
    @ObservationIgnored private var opened = false
    @ObservationIgnored private let logger = Logger(subsystem: "com.carstensingh.margin", category: "reader")

    init(
        paperID: PaperID,
        papers: any PaperRepository,
        bookmarks: any BookmarkRepository,
        files: any PaperFileStoring,
        pages: any PageCounting,
        factory: any ReadingViewStrategyFactory,
        sections: any BookmarkSectionFinding,
        preferences: any ReaderPreferenceStoring,
        lastPositions: any LastPositionStoring,
        appearance: ReadingAppearance,
        highlights: (any HighlightRepository)? = nil,
        highlightSections: (any HighlightSectionFinding)? = nil,
        colors: any HighlightColorRemembering = DefaultsHighlightColorMemory(),
        highlighting: ReadingHighlights = ReadingHighlights(),
        startAnchor: TextAnchor? = nil,
        copy: @escaping @MainActor (String) -> Void = { _ in },
        close: @escaping @MainActor () -> Void
    ) {
        self.highlights = highlights
        self.highlightSections = highlightSections
        self.colors = colors
        self.highlighting = highlighting
        self.startAnchor = startAnchor
        self.copy = copy
        self.paperID = paperID
        self.papers = papers
        self.bookmarks = bookmarks
        self.files = files
        self.pages = pages
        self.factory = factory
        self.sections = sections
        self.preferences = preferences
        self.lastPositions = lastPositions
        appearance.textSize = preferences.textSize.points ?? ReadingAppearance.baseSize
        self.appearance = appearance
        self.close = close
        highlighting.onTap = { [weak self] id in
            self?.openNote(id)
        }
    }

    var showsJumpBack: Bool {
        !returnStack.isEmpty
    }

    var jumpBackLabel: String {
        guard let target = returnStack.saved.last else { return "" }
        let page = target.pageIndex + 1
        let marked = bookmark.map { BookmarkPlacement.position(of: $0, mode: target.mode) }
        return marked == target ? "Back to bookmark · page \(page)" : "Back to page \(page)"
    }

    var bookmarkLabel: String? {
        guard let bookmark else { return nil }
        let page = "Page \(bookmark.pageIndex + 1)"
        return bookmarkSection.map { "\(page) · \($0)" } ?? page
    }

    var textSizeLabel: String {
        "\(appearance.textSize) pt"
    }

    var canShrinkText: Bool {
        preferences.textSize.smaller != nil
    }

    var canEnlargeText: Bool {
        preferences.textSize.larger != nil
    }

    func open() async {
        guard !opened else { return }
        opened = true
        do {
            guard let snapshot = try await papers.paper(paperID) else {
                throw PersistenceError.notFound(paperID.rawValue)
            }
            let url = files.url(for: snapshot.fileName)
            guard let count = await pages.pageCount(of: url), count > 0 else {
                throw ExtractionError.documentUnavailable
            }
            let handle = PaperHandle(id: paperID, fileURL: url, pageCount: count)
            paper = handle
            bookmark = try await bookmarks.bookmark(for: paperID)
            mode = snapshot.preferredReadingMode
            show(startPosition(pageCount: count))
            await reloadHighlights()
            try await papers.update(paperID, .lastOpened(.now))
            await refreshSection()
        } catch {
            logger.error("Reader could not open paper: \(error)")
            failure = UserMessage(title: "This paper can't be opened", detail: nil)
        }
    }

    func leave() {
        close()
    }

    func dismissFailure() {
        failure = nil
        close()
    }

    func switchMode(to target: ReadingMode) {
        guard target != mode, paper != nil else { return }
        show(ReadingPosition(pageIndex: position.pageIndex, anchor: position.anchor, mode: target))
        Task { await persist(target) }
    }

    func placeBookmark() async {
        do {
            _ = try await bookmarks.place(BookmarkPlacement.draft(for: position), for: paperID)
            bookmark = try await bookmarks.bookmark(for: paperID)
            await refreshSection()
        } catch {
            logger.error("Bookmark could not be placed: \(error)")
            failure = UserMessage(title: "Bookmark can't be saved", detail: nil)
        }
    }

    func jumpToBookmark() {
        guard let bookmark else { return }
        let target = BookmarkPlacement.position(of: bookmark, mode: mode)
        guard target != position else { return }
        returnStack.save(position)
        move(to: target)
    }

    func detour(to target: ReadingPosition) {
        returnStack.save(position)
        if target.mode != mode {
            show(target)
            Task { await persist(target.mode) }
        } else {
            move(to: target)
        }
    }

    func returnFromJump() {
        guard let previous = returnStack.restore() else { return }
        if previous.mode != mode {
            show(previous)
            Task { await persist(previous.mode) }
        } else {
            move(to: previous)
        }
    }

    func shrinkText() {
        guard let choice = preferences.textSize.smaller else { return }
        apply(choice)
    }

    func enlargeText() {
        guard let choice = preferences.textSize.larger else { return }
        apply(choice)
    }

    private func apply(_ choice: TextSizeChoice) {
        preferences.textSize = choice
        appearance.textSize = choice.points ?? ReadingAppearance.baseSize
    }

    private func startPosition(pageCount: Int) -> ReadingPosition {
        let first = ReadingPosition(pageIndex: 0, anchor: nil, mode: mode)
        if let startAnchor, startAnchor.pageIndex < pageCount {
            return ReadingPosition(pageIndex: startAnchor.pageIndex, anchor: startAnchor, mode: mode)
        }
        let choice = preferences.openPapersAt
        if choice == .bookmark, let bookmark {
            return BookmarkPlacement.position(of: bookmark, mode: mode)
        }
        guard let last = lastPositions.position(for: paperID), last.pageIndex < pageCount else { return first }
        return ReadingPosition(pageIndex: last.pageIndex, anchor: last.anchor, mode: mode)
    }

    var selection: ReadingSelection? {
        highlighting.isScrolling ? nil : highlighting.selection
    }

    func observeHighlights() async {
        guard let highlights else { return }
        for await _ in highlights.changes {
            await reloadHighlights()
        }
    }

    func reloadHighlights() async {
        guard let highlights else { return }
        do {
            highlighting.marks = HighlightFormatting.sorted(try await highlights.highlights(for: paperID))
        } catch {
            logger.error("Highlights could not be loaded: \(error)")
        }
    }

    @discardableResult
    func highlightSelection(_ color: HighlightColor? = nil) async -> HighlightSnapshot? {
        guard let anchor = highlighting.selection?.anchor else { return nil }
        guard let highlights, let paper else {
            failure = UserMessage(title: "Highlight can't be saved", detail: nil)
            return nil
        }
        let chosen = color ?? colors.lastColor
        highlighting.clearSelection()
        do {
            let document = DocumentHandle(paperID: paper.id, fileURL: paper.fileURL)
            let section = await highlightSections?.section(for: anchor, in: document)
            let draft = HighlightDraft(paperID: paperID, anchor: anchor, section: section, color: chosen, note: nil)
            let id = try await highlights.insert(draft)
            colors.lastColor = chosen
            await reloadHighlights()
            return highlighting.marks.first { $0.id == id }
        } catch {
            logger.error("Highlight could not be saved: \(error)")
            failure = UserMessage(title: "Highlight can't be saved", detail: nil)
            return nil
        }
    }

    func noteSelection() async {
        guard let saved = await highlightSelection() else { return }
        openNote(saved.id)
    }

    func copySelection() {
        guard let quoted = highlighting.selection?.anchor.quoted else { return }
        copy(quoted)
        highlighting.clearSelection()
    }

    func openNote(_ id: HighlightID) {
        guard let highlights, let highlight = highlighting.marks.first(where: { $0.id == id }) else { return }
        highlighting.clearSelection()
        note = HighlightNoteViewModel(highlight: highlight, highlights: highlights, colors: colors) { [weak self] in
            self?.note = nil
            Task { await self?.reloadHighlights() }
        }
    }

    func showHighlights() {
        guard let highlights else { return }
        highlighting.clearSelection()
        highlightsList = HighlightsViewModel(
            paperID: paperID,
            papers: papers,
            highlights: highlights,
            open: { [weak self] highlight in
                self?.showsHighlights = false
                self?.jump(to: highlight)
            },
            close: { [weak self] in
                self?.showsHighlights = false
            },
            copy: copy
        )
        showsHighlights = true
    }

    func jump(to highlight: HighlightSnapshot) {
        detour(to: ReadingPosition(pageIndex: highlight.anchor.pageIndex, anchor: highlight.anchor, mode: mode))
    }

    func moved(to reported: ReadingPosition) {
        guard reported.mode == mode else { return }
        position = reported
    }

    func modeRequested(at requested: ReadingPosition) {
        guard requested.mode != mode, paper != nil else { return }
        show(requested)
        Task { await persist(requested.mode) }
    }

    private func move(to target: ReadingPosition) {
        position = target
        strategy?.scroll(to: target)
    }

    private func show(_ target: ReadingPosition) {
        guard let paper else { return }
        highlighting.clearSelection()
        mode = target.mode
        position = target
        let next = factory.make(target.mode)
        strategy = next
        readingView = next.makeView(paper: paper, position: target, events: events)
        viewToken += 1
    }

    private var events: ReadingEvents {
        ReadingEvents(
            onSelection: { _ in },
            onReferenceMention: { _ in },
            onPositionChange: { [weak self] reported in
                Task { @MainActor in self?.moved(to: reported) }
            },
            onModeRequest: { [weak self] requested in
                Task { @MainActor in self?.modeRequested(at: requested) }
            }
        )
    }

    private func persist(_ mode: ReadingMode) async {
        do {
            try await papers.update(paperID, .preferredReadingMode(mode))
        } catch {
            logger.error("Reading mode could not be saved: \(error)")
        }
    }

    private func refreshSection() async {
        guard let bookmark, let paper else {
            bookmarkSection = nil
            return
        }
        bookmarkSection = nil
        let found = await sections.section(for: bookmark, in: DocumentHandle(paperID: paper.id, fileURL: paper.fileURL))
        if self.bookmark?.id == bookmark.id {
            bookmarkSection = found
        }
    }
}
