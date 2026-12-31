// Selectable paragraph text on UITextView: draws highlight marks, reports selections, link and mark taps.
import SwiftUI
import UIKit

struct ReflowedMark: Equatable, Sendable {
    var id: HighlightID
    var range: NSRange
    var color: HighlightColor
    var note: String?
}

final class ReflowedSelectionView: UIView, UITextSelectionHighlightView {
    var selectionRects: [UITextSelectionRect] = [] {
        didSet { setNeedsDisplay() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func draw(_ rect: CGRect) {
        UIColor(ReadingStyle.accentSoft).setFill()
        for selection in selectionRects {
            UIBezierPath(rect: selection.rect).fill()
        }
    }
}

final class ReflowedHandleView: UIView, UITextSelectionHandleView {
    var direction: NSDirectionalRectEdge = .leading {
        didSet { setNeedsDisplay() }
    }

    var isVertical = false

    var customShape: UIBezierPath?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        nil
    }

    func preferredFrame(for rect: CGRect) -> CGRect {
        let dot = ReadingStyle.reflowedHandleDot
        let top = direction == .leading ? rect.minY - dot + 2 : rect.minY
        return CGRect(x: rect.midX - dot / 2, y: top, width: dot, height: rect.height + dot - 2)
    }

    override func draw(_ rect: CGRect) {
        let dot = ReadingStyle.reflowedHandleDot
        UIColor(ReadingStyle.accent).setFill()
        UIBezierPath(rect: CGRect(x: bounds.midX - 1, y: 0, width: 2, height: bounds.height)).fill()
        let top = direction == .leading ? 0 : bounds.height - dot
        UIBezierPath(ovalIn: CGRect(x: bounds.midX - dot / 2, y: top, width: dot, height: dot)).fill()
    }
}

final class ReflowedMarkTextView: UITextView {
    var marks: [ReflowedMark] = [] {
        didSet {
            if marks != oldValue { setNeedsLayout() }
        }
    }

    private var markLayers: [CAShapeLayer] = []
    private var stylesSelection = false
    private var handles: [ReflowedHandleView] = []
    private weak var selectionView: UIView?
    private var retired: [UIView] = []

    func styleSelection() {
        guard !stylesSelection, let display = interactions.compactMap({ $0 as? UITextSelectionDisplayInteraction }).first else { return }
        stylesSelection = true
        display.highlightView = ReflowedSelectionView()
        let lead = ReflowedHandleView()
        let trail = ReflowedHandleView()
        trail.direction = .trailing
        retired = display.handleViews
        display.handleViews = [lead, trail]
        handles = [lead, trail]
        selectionView = display.highlightView
        showHandles(selectedRange.length > 0)
    }

    func showHandles(_ shown: Bool) {
        if let host = retired.compactMap(\.superview).first ?? handles.compactMap(\.superview).first ?? selectionView?.superview {
            for handle in handles where handle.superview == nil { host.addSubview(handle) }
        }
        retired.forEach { $0.removeFromSuperview() }
        handles.forEach { $0.isHidden = !shown }
    }
    private var observesStyle = false
    private var markAreas: [(id: HighlightID, rects: [CGRect])] = []

    override func layoutSubviews() {
        super.layoutSubviews()
        drawMarks()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        styleSelection()
        guard !observesStyle else { return }
        observesStyle = true
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: ReflowedMarkTextView, _: UITraitCollection) in
            view.setNeedsLayout()
        }
    }

    func mark(at point: CGPoint) -> HighlightID? {
        markAreas.first { area in area.rects.contains { $0.contains(point) } }?.id
    }

    func lineRects(for range: NSRange) -> [CGRect] {
        guard
            let start = position(from: beginningOfDocument, offset: range.location),
            let end = position(from: start, offset: range.length),
            let span = textRange(from: start, to: end)
        else { return [] }
        var lines: [CGRect] = []
        for rect in segments(for: range) ?? selectionRects(for: span).map(\.rect) where rect.width > 0.5 && !rect.isNull {
            if let last = lines.indices.last, abs(lines[last].midY - rect.midY) < 2 {
                lines[last] = lines[last].union(rect)
            } else {
                lines.append(rect)
            }
        }
        return lines
    }

    private func segments(for range: NSRange) -> [CGRect]? {
        guard
            let layout = textLayoutManager,
            let content = layout.textContentManager,
            let start = content.location(content.documentRange.location, offsetBy: range.location),
            let end = content.location(start, offsetBy: range.length),
            let span = NSTextRange(location: start, end: end)
        else { return nil }
        var found: [CGRect] = []
        let inset = textContainerInset
        layout.enumerateTextSegments(in: span, type: .standard, options: []) { _, frame, _, _ in
            found.append(frame.offsetBy(dx: inset.left, dy: inset.top))
            return true
        }
        return found.isEmpty ? nil : found
    }

    var itemID: String?

    private var enclosing: UIScrollView? {
        var view = superview
        while let current = view {
            if let scroll = current as? UIScrollView { return scroll }
            view = current.superview
        }
        return nil
    }

    var travel: (offset: CGFloat, screen: CGFloat)? {
        guard window != nil, let scroll = enclosing else { return nil }
        return (scroll.contentOffset.y, scroll.bounds.height)
    }

    func topCharacter() -> Int? {
        guard window != nil, let scroll = enclosing else { return nil }
        let line = convert(CGPoint(x: 0, y: scroll.contentOffset.y + scroll.adjustedContentInset.top), from: scroll).y
        guard line > 2 else { return 0 }
        guard line < bounds.height, let position = closestPosition(to: CGPoint(x: 1, y: line + 2)) else { return nil }
        return offset(from: beginningOfDocument, to: position)
    }

    func scrollEnclosing(to character: Int) -> Bool {
        guard window != nil, let scroll = enclosing, character < textStorage.length else { return false }
        guard let line = lineRects(for: NSRange(location: character, length: 1)).first else { return false }
        let inset = scroll.adjustedContentInset
        let wanted = convert(line.origin, to: scroll).y - inset.top
        let limit = max(scroll.contentSize.height - scroll.bounds.height + inset.bottom, -inset.top)
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: min(wanted, limit)), animated: false)
        return true
    }

    override var accessibilityLabel: String? {
        get { text }
        set {}
    }

    override var accessibilityValue: String? {
        get {
            let source = (text ?? "") as NSString
            let spoken = marks.filter { NSMaxRange($0.range) <= source.length }
                .map { "\($0.color.rawValue.capitalized) highlight: \(source.substring(with: $0.range))" }
            return spoken.isEmpty ? nil : spoken.joined(separator: ". ")
        }
        set {}
    }

    private func drawMarks() {
        markLayers.forEach { $0.removeFromSuperlayer() }
        markLayers = []
        markAreas = []
        for mark in marks {
            let lines = lineRects(for: mark.range)
            guard !lines.isEmpty else { continue }
            let path = UIBezierPath()
            for (index, line) in lines.enumerated() {
                var corners: UIRectCorner = []
                if index == 0 { corners.formUnion([.topLeft, .topRight]) }
                if index == lines.count - 1 { corners.formUnion([.bottomLeft, .bottomRight]) }
                let radius = ReadingStyle.markRadius
                path.append(UIBezierPath(
                    roundedRect: line.insetBy(dx: -ReadingStyle.markOutset, dy: 0),
                    byRoundingCorners: corners,
                    cornerRadii: CGSize(width: radius, height: radius)
                ))
            }
            let shape = CAShapeLayer()
            shape.path = path.cgPath
            shape.fillColor = UIColor(AppStyle.highlight(mark.color)).resolvedColor(with: traitCollection).cgColor
            layer.insertSublayer(shape, at: 0)
            markLayers.append(shape)
            markAreas.append((mark.id, lines))
        }
    }
}

struct ReflowedTextView: UIViewRepresentable {
    let text: NSAttributedString
    let marks: [ReflowedMark]
    let isActive: Bool
    let refresh: Int
    let onSelect: (NSRange?, CGRect) -> Void
    let onLink: (URL) -> Void
    let onMark: (HighlightID) -> Void
    var onAttach: (ReflowedMarkTextView) -> Void = { _ in }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> ReflowedMarkTextView {
        let view = ReflowedMarkTextView()
        view.isEditable = false
        view.isSelectable = true
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.clipsToBounds = false
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.linkTextAttributes = [:]
        view.tintColor = UIColor(ReadingStyle.accent)
        view.delegate = context.coordinator
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)
        view.isAccessibilityElement = true
        view.accessibilityTraits = .staticText
        onAttach(view)
        return view
    }

    func updateUIView(_ view: ReflowedMarkTextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        onAttach(view)
        if !view.attributedText.isEqual(to: text) {
            view.attributedText = text
            let lift = ReflowedParagraphText.lift(of: text)
            view.textContainerInset = UIEdgeInsets(top: -lift, left: 0, bottom: lift, right: 0)
        }
        view.marks = marks
        if coordinator.wasActive, !isActive {
            if view.selectedRange.length > 0 { view.selectedTextRange = nil }
            if view.isFirstResponder { view.resignFirstResponder() }
        }
        coordinator.wasActive = isActive
        if coordinator.refresh != refresh {
            coordinator.refresh = refresh
            if isActive { coordinator.report(view) }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ReflowedMarkTextView, context: Context) -> CGSize? {
        let width = proposal.width ?? ReadingStyle.columnWidth
        guard width.isFinite, width > 0 else { return nil }
        let fitted = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: fitted.height.rounded(.up))
    }

    static func dismantleUIView(_ view: ReflowedMarkTextView, coordinator: Coordinator) {
        if coordinator.wasActive {
            coordinator.parent.onSelect(nil, .zero)
        }
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: ReflowedTextView
        var wasActive = false
        var refresh = 0

        init(_ parent: ReflowedTextView) {
            self.parent = parent
            self.refresh = parent.refresh
        }

        func report(_ view: UITextView) {
            let range = view.selectedRange
            (view as? ReflowedMarkTextView)?.showHandles(range.length > 0)
            var frame = CGRect.zero
            if range.length > 0, let marked = view as? ReflowedMarkTextView {
                let union = marked.lineRects(for: range).reduce(CGRect.null) { $0.union($1) }
                frame = union.isNull ? .zero : view.convert(union, to: nil)
            }
            let selected: NSRange? = range.length > 0 && frame != .zero ? range : nil
            Task { @MainActor [weak self] in
                self?.parent.onSelect(selected, frame)
            }
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            report(textView)
        }

        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
            UIMenu(children: [])
        }

        func textView(_ textView: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
            guard case .link(let url) = textItem.content else { return defaultAction }
            return UIAction { [weak self] _ in
                self?.parent.onLink(url)
            }
        }

        func textView(_ textView: UITextView, menuConfigurationFor textItem: UITextItem, defaultMenu: UIMenu) -> UITextItem.MenuConfiguration? {
            nil
        }

        @objc func tapped(_ recognizer: UITapGestureRecognizer) {
            guard let view = recognizer.view as? ReflowedMarkTextView, view.selectedRange.length == 0 else { return }
            if let id = view.mark(at: recognizer.location(in: view)) {
                parent.onMark(id)
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
