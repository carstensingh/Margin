// Renders one reflowed item by kind: heading, paragraph with mentions, caption or page crop.
import SwiftUI

struct ReflowedBlockView: View {
    let item: ReflowedItem
    let model: ReflowedReadingModel

    @ScaledMetric(relativeTo: .body) private var bodyLine = ReadingStyle.bodyLine
    @ScaledMetric(relativeTo: .title3) private var sectionLine = ReadingStyle.sectionLine
    @ScaledMetric(relativeTo: .callout) private var quoteLine = ReadingStyle.quoteLine

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, ReadingStyle.textGutter)
    }

    @ViewBuilder private var content: some View {
        if item.isPage {
            page
        } else {
            block
        }
    }

    @ViewBuilder private var page: some View {
        if model.unshown.contains(item.id) {
            PagePlaceholderView(pageNumber: item.pageIndex + 1)
                .aspectRatio(max(item.bounds.width, 1) / max(item.bounds.height, 1), contentMode: .fit)
        } else {
            Button {
                model.requestColumnView(of: item)
            } label: {
                VStack(alignment: .leading, spacing: ReadingStyle.cropSpacing) {
                    quote(Text(item.text))
                    container(vertical: 0, horizontal: 0) {
                        crop.frame(maxWidth: .infinity)
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder private var block: some View {
        switch item.kind {
        case .heading:
            Text(scripted(AttributedString(item.text), size: ReadingStyle.sectionSize, font: ReadingStyle.section(scale: model.textScale * ReadingStyle.scriptScale, face: model.face)))
                .font(ReadingStyle.section(scale: model.textScale, face: model.face))
                .lineHeight(.exact(points: sectionLine * model.textScale))
                .foregroundStyle(ReadingStyle.inkPrimary)
                .accessibilityAddTraits(.isHeader)
        case .paragraph:
            selectable(paragraph)
        case .caption:
            selectable(quoted(item.text))
        case .footnote:
            VStack(alignment: .leading, spacing: ReadingStyle.cropSpacing) {
                ReadingStyle.lineStrong
                    .frame(width: ReadingStyle.footnoteRule.width, height: ReadingStyle.footnoteRule.height)
                selectable(quoted(item.text, raised: [model.footnoteMarker(of: item.text)].compactMap { $0 }))
            }
        case .figure:
            VStack(alignment: .leading, spacing: ReadingStyle.cropSpacing) {
                container(vertical: 0, horizontal: 0) {
                    crop.frame(maxWidth: .infinity)
                }
                if let text = item.caption {
                    selectable(quoted(text))
                }
            }
        case .table:
            VStack(alignment: .leading, spacing: ReadingStyle.cropSpacing) {
                if let text = item.caption {
                    selectable(quoted(text))
                }
                if isWide {
                    ReflowedWideCropView(vertical: 8, horizontal: 6, size: cropSize) { crop }
                } else {
                    container(vertical: 8, horizontal: 6) {
                        crop.frame(maxWidth: .infinity)
                    }
                }
            }
        case .equation:
            if isWide {
                ReflowedWideCropView(vertical: 16, horizontal: 12, size: cropSize) { crop }
            } else {
                container(vertical: 16, horizontal: 12) {
                    crop
                        .frame(maxWidth: cropSize.width)
                        .frame(maxWidth: .infinity)
                }
            }
        case .other:
            EmptyView()
        }
    }

    private var cropSize: CGSize {
        CGSize(width: item.bounds.width + 4, height: item.bounds.height + 4)
    }

    private var isWide: Bool {
        cropSize.width > ReadingStyle.columnWidth
    }

    private var paragraph: NSAttributedString {
        let raised = item.markers.compactMap { marker -> Range<String.Index>? in
            guard let range = model.citation(of: marker, in: item.text), item.text[range] == marker else { return nil }
            return range
        }
        return ReflowedParagraphText.make(
            item.text,
            links: model.links(for: item),
            raised: raised,
            scripts: item.scripts,
            scale: model.textScale,
            line: bodyLine * model.textScale,
            face: model.face
        )
    }

    @ScaledMetric(relativeTo: .footnote) private var noteLine = ReadingStyle.noteLine

    @ViewBuilder private func selectable(_ text: NSAttributedString) -> some View {
        let notes = model.marks(for: item).filter { !($0.note ?? "").isEmpty }
        if notes.isEmpty {
            selection(text)
        } else {
            VStack(alignment: .leading, spacing: ReadingStyle.blockSpacing) {
                selection(text)
                ForEach(notes, id: \.id) { mark in
                    Button {
                        model.highlights.mediator.send(.markTapped(mark.id))
                    } label: {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "pencil")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(ReadingStyle.inkPrimary.opacity(0.7))
                                .frame(width: ReadingStyle.noteIcon, height: noteLine)
                            Text(mark.note ?? "")
                                .font(.footnote)
                                .lineHeight(.exact(points: noteLine))
                                .foregroundStyle(ReadingStyle.inkSecondary)
                                .multilineTextAlignment(.leading)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("highlight-note")
                }
            }
        }
    }

    private func selection(_ text: NSAttributedString) -> some View {
        ReflowedTextView(
            text: text,
            marks: model.marks(for: item),
            isActive: model.highlights.selection?.source == item.id,
            refresh: model.highlights.refresh,
            onSelect: { range, frame in model.select(range, frame: frame, in: item) },
            onLink: { _ = model.open($0) },
            onMark: { model.highlights.mediator.send(.markTapped($0)) },
            onAttach: { view in
                if item.kind == .paragraph { model.attach(view, to: item.id) }
            }
        )
    }

    private func quoted(_ shown: String, raised: [Range<String.Index>] = []) -> NSAttributedString {
        ReflowedParagraphText.make(
            shown,
            links: [],
            raised: raised,
            scripts: shown == (item.caption ?? item.text) ? item.scripts : [],
            scale: model.textScale,
            line: quoteLine * model.textScale,
            size: ReadingStyle.quoteSize,
            style: .callout,
            color: UIColor(ReadingStyle.inkSecondary),
            face: model.face
        )
    }

    private func scripted(_ shown: AttributedString, size: CGFloat, font: Font) -> AttributedString {
        guard !item.scripts.isEmpty else { return shown }
        let source = item.caption ?? item.text
        var text = shown
        var cursor = source.startIndex
        var offset = 0
        for run in item.scripts.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) where run.range.lowerBound >= offset {
            guard
                let lower = source.index(cursor, offsetBy: run.range.lowerBound - offset, limitedBy: source.endIndex),
                let upper = source.index(lower, offsetBy: run.range.count, limitedBy: source.endIndex)
            else { break }
            let rise = run.kind == .superscript ? ReadingStyle.superscriptRise : ReadingStyle.subscriptDrop
            raise(lower..<upper, of: source, in: &text, size: size, font: font, rise: rise)
            cursor = upper
            offset = run.range.upperBound
        }
        return text
    }

    private func raise(_ range: Range<String.Index>, of source: String, in text: inout AttributedString, size: CGFloat, font: Font, rise: CGFloat = ReadingStyle.superscriptRise) {
        guard
            let lower = AttributedString.Index(range.lowerBound, within: text),
            let upper = AttributedString.Index(range.upperBound, within: text)
        else { return }
        text[lower..<upper].font = font
        text[lower..<upper].baselineOffset = size * model.textScale * rise
    }

    private func quote(_ text: Text) -> some View {
        text
            .font(ReadingStyle.quote(scale: model.textScale, face: model.face))
            .lineHeight(.exact(points: quoteLine * model.textScale))
            .foregroundStyle(ReadingStyle.inkSecondary)
    }

    private func container(vertical: CGFloat, horizontal: CGFloat, @ViewBuilder content: () -> some View) -> some View {
        content()
            .padding(.vertical, vertical)
            .padding(.horizontal, horizontal)
            .frame(maxWidth: .infinity)
            .background(ReadingStyle.paper)
            .clipShape(.rect(cornerRadius: ReadingStyle.cropRadius))
            .overlay(RoundedRectangle(cornerRadius: ReadingStyle.cropRadius).strokeBorder(ReadingStyle.hairline, lineWidth: 1))
    }

    @ViewBuilder private var crop: some View {
        let bounds = item.bounds
        let ratio = max(bounds.width, 1) / max(bounds.height, 1)
        Group {
            if let image = model.crops[item.id] {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(ratio, contentMode: .fit)
            } else {
                Color.clear
                    .aspectRatio(ratio, contentMode: .fit)
            }
        }
        .task { await model.cropAppeared(item) }
        .onDisappear { model.cropDisappeared(item.id) }
        .contentShape(.rect)
        .onTapGesture {
            if !item.isPage { model.openCrop(item) }
        }
        .accessibilityElement()
        .accessibilityLabel(item.text)
        .accessibilityAddTraits(item.isPage ? [] : .isButton)
        .accessibilityIdentifier(item.isPage ? "page-crop" : "\(item.kind.rawValue)-crop")
    }
}
