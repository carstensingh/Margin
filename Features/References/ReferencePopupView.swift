// Frames 09, 09b and 09c: the figure, table or equation card with zoom, pan and Go to.
import SwiftUI

struct CappedHeight: Layout {
    let limit: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let height = min(proposal.height ?? limit, limit)
        let fitted = content.sizeThatFits(ProposedViewSize(width: proposal.width, height: height))
        return CGSize(width: fitted.width, height: min(fitted.height, limit))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

struct ReferencePopupView: View {
    let popup: ReferencePopup
    let face: ReadingFace
    let load: () async -> CGImage?
    let onClose: () -> Void
    let onGo: () -> Void

    @State private var image: CGImage?
    @State private var steadyZoom: CGFloat = 1
    @State private var pinch: CGFloat = 1
    @State private var steadyOffset: CGSize = .zero
    @State private var drag: CGSize = .zero

    private static let cardWidth: CGFloat = 370
    private static let imageFill = Color(red: 0xF7 / 255, green: 0xF3 / 255, blue: 0xEC / 255)

    private var zoom: CGFloat {
        min(max(steadyZoom * pinch, 1), 6)
    }

    private var imageHeight: CGFloat {
        popup.kind == .equation ? 180 : 250
    }

    private var top: CGFloat {
        popup.kind == .equation ? 300 : 170
    }

    var body: some View {
        ZStack(alignment: .top) {
            AppStyle.scrim
                .contentShape(.rect)
                .onTapGesture(perform: onClose)
                .accessibilityHidden(true)
            card
                .padding(.top, top)
        }
        .ignoresSafeArea()
        .task(id: popup.id) {
            image = await load()
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            header
            imageArea
            if popup.caption != nil || popup.action != nil {
                details
            }
        }
        .frame(width: Self.cardWidth)
        .background(AppStyle.elevated)
        .clipShape(.rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(AppStyle.lineHairline, lineWidth: 1))
        .shadow(color: .black.opacity(0.25), radius: 16, x: 0, y: 12)
        .accessibilityAddTraits(.isModal)
    }

    private var header: some View {
        HStack(spacing: 0) {
            Text(popup.title)
                .font(AppStyle.font(.headline))
                .foregroundStyle(AppStyle.inkPrimary)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            ReaderGlassButton(symbol: "xmark", label: "Close", action: onClose)
        }
        .padding(.leading, 18)
        .padding(.trailing, 10)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .frame(height: 60)
    }

    private var imageArea: some View {
        GeometryReader { proxy in
            ZStack {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .padding(.horizontal, popup.kind == .equation ? 16 : 0)
                        .scaleEffect(zoom)
                        .offset(clamped(offset, in: proxy.size))
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .contentShape(.rect)
            .gesture(magnify(in: proxy.size))
            .simultaneousGesture(pan(in: proxy.size))
        }
        .frame(height: imageHeight)
        .background(popup.kind == .equation ? AppStyle.paper : Self.imageFill)
        .clipped()
        .overlay(alignment: .topTrailing) { badge }
        .accessibilityElement()
        .accessibilityLabel(popup.title)
        .accessibilityValue(zoomLabel)
        .accessibilityIdentifier("reference-image")
    }

    private var zoomLabel: String {
        String(format: "%.1f×", Double(zoom))
    }

    private var badge: some View {
        Text(zoomLabel)
            .font(AppStyle.font(.caption))
            .foregroundStyle(AppStyle.inkSecondary)
            .frame(width: 58, height: 26)
            .background(AppStyle.glass, in: .capsule)
            .overlay(Capsule().strokeBorder(AppStyle.lineHairline, lineWidth: 1))
            .padding(12)
            .allowsHitTesting(false)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let caption = popup.caption {
                CappedHeight(limit: 184) {
                    ViewThatFits(in: .vertical) {
                        captionText(caption)
                        ScrollView { captionText(caption) }
                    }
                }
                .accessibilityIdentifier("reference-caption")
            }
            if let action = popup.action {
                Button(action: onGo) {
                    Text(action)
                        .font(AppStyle.font(.headline))
                        .foregroundStyle(AppStyle.inkOnAccent)
                        .frame(maxWidth: .infinity)
                        .frame(height: AppStyle.Size.buttonHeight)
                        .background(AppStyle.accent, in: .rect(cornerRadius: AppStyle.Radius.card))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 14)
        .padding([.horizontal, .bottom], 18)
    }

    private func captionText(_ caption: String) -> some View {
        Text(caption)
            .font(ReadingStyle.quote(scale: 1, face: face))
            .lineHeight(.exact(points: ReadingStyle.quoteLine))
            .foregroundStyle(AppStyle.inkPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var offset: CGSize {
        CGSize(width: steadyOffset.width + drag.width, height: steadyOffset.height + drag.height)
    }

    private func clamped(_ offset: CGSize, in size: CGSize) -> CGSize {
        let reachX = size.width * (zoom - 1) / 2
        let reachY = size.height * (zoom - 1) / 2
        return CGSize(width: min(max(offset.width, -reachX), reachX), height: min(max(offset.height, -reachY), reachY))
    }

    private func magnify(in size: CGSize) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                pinch = value.magnification
            }
            .onEnded { _ in
                steadyZoom = zoom
                pinch = 1
                steadyOffset = clamped(steadyOffset, in: size)
            }
    }

    private func pan(in size: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                drag = value.translation
            }
            .onEnded { _ in
                steadyOffset = clamped(offset, in: size)
                drag = .zero
            }
    }
}
