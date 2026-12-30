// Scrolling one-column view of the paper's extracted text, matching frame 05.
import SwiftUI

@MainActor
final class ReflowedLandingBudget {
    private var token = 0
    private var remaining = 0
    private var top: CGFloat?

    private func follow(_ jump: ReflowedJump) {
        guard jump.token != token else { return }
        token = jump.token
        remaining = 3
        top = nil
    }

    func finish(for jump: ReflowedJump) {
        follow(jump)
        remaining = 0
    }

    func spend(for jump: ReflowedJump) -> Bool {
        follow(jump)
        guard remaining > 0 else { return false }
        remaining -= 1
        return true
    }

    func seen(_ top: CGFloat, for jump: ReflowedJump) {
        follow(jump)
        self.top = top
    }

    func isSettled(_ jump: ReflowedJump, at line: CGFloat) -> Bool {
        follow(jump)
        return top.map { abs($0 - line) < 1 } ?? false
    }
}

struct ReflowedItemEdge: Equatable, Sendable {
    var targetTop: CGFloat?
    var coversTop: Bool
}

struct ReflowedPageView: View {
    let model: ReflowedReadingModel

    @State private var position = ScrollPosition(idType: String.self)
    @State private var budget = ReflowedLandingBudget()

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: ReadingStyle.blockSpacing) {
                    ForEach(0..<max(model.paper.pageCount, 0), id: \.self) { page in
                        if let items = model.items[page] {
                            if items.isEmpty {
                                Color.clear
                                    .frame(height: 0)
                                    .id(ReflowedReadingModel.placeholderID(page))
                            }
                            ForEach(items) { item in
                                let isTarget = item.id == model.jump?.id
                                ReflowedBlockView(item: item, model: model)
                                    .onGeometryChange(for: ReflowedItemEdge.self) { proxy in
                                        let frame = proxy.frame(in: .scrollView)
                                        let line = ReadingStyle.reflowedTopInset + 1
                                        return ReflowedItemEdge(
                                            targetTop: isTarget ? frame.minY.rounded() : nil,
                                            coversTop: frame.minY <= line && frame.maxY > line
                                        )
                                    } action: { edge in
                                        moved(item.id, to: edge)
                                    }
                            }
                        } else {
                            Color.clear
                                .frame(height: 400)
                                .id(ReflowedReadingModel.placeholderID(page))
                                .task { await model.load(page: page) }
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollPosition($position, anchor: .top)
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .onScrollPhaseChange { _, phase in
                if phase == .tracking || phase == .interacting {
                    model.userScrolled()
                }
                if phase != .tracking {
                    model.scrollPhaseChanged(isMoving: phase != .idle)
                }
            }
            .contentMargins(.top, ReadingStyle.reflowedTopInset, for: .scrollContent)
            .contentMargins(.bottom, ReadingStyle.reflowedBottomFade, for: .scrollContent)
            .scrollIndicators(.hidden)
            fade(from: .bottom, height: ReadingStyle.reflowedBottomFade)
        }
        .ignoresSafeArea(.container, edges: .bottom)
        .overlay(alignment: .top) {
            VStack(spacing: 0) {
                ReadingStyle.page
                    .ignoresSafeArea(.container, edges: .top)
                    .frame(height: ReadingStyle.chromeBand)
                fade(from: .top, height: ReadingStyle.reflowedTopInset - ReadingStyle.chromeBand)
            }
        }
        .background(ReadingStyle.page.ignoresSafeArea())
        .environment(\.openURL, OpenURLAction { url in
            model.open(url) ? .handled : .systemAction
        })
        .onChange(of: model.jump, initial: true) { _, jump in
            guard let jump else { return }
            position.scrollTo(id: jump.id, anchor: .top)
        }
        .task(id: model.jump) {
            guard let jump = model.jump else { return }
            for round in 0..<40 {
                do {
                    try await Task.sleep(for: .milliseconds(60))
                } catch {
                    return
                }
                if jump.character != nil, model.land(jump) {
                    budget.finish(for: jump)
                } else if !budget.isSettled(jump, at: ReadingStyle.reflowedTopInset) {
                    position.scrollTo(id: jump.id, anchor: nudged(round))
                }
            }
        }
    }

    private func nudged(_ round: Int) -> UnitPoint {
        UnitPoint(x: 0.5, y: 0.0001 * CGFloat(round % 2 + 1))
    }

    private func moved(_ id: String, to edge: ReflowedItemEdge) {
        if edge.coversTop {
            model.visibleItemChanged(id)
        }
        guard let top = edge.targetTop, let jump = model.jump, jump.id == id else { return }
        budget.seen(top, for: jump)
        guard abs(top - ReadingStyle.reflowedTopInset) >= 1, budget.spend(for: jump) else { return }
        position.scrollTo(id: id, anchor: nudged(jump.token))
    }

    private func fade(from edge: UnitPoint, height: CGFloat) -> some View {
        LinearGradient(
            colors: [ReadingStyle.page, ReadingStyle.page.opacity(0)],
            startPoint: edge,
            endPoint: edge == .top ? .bottom : .top
        )
        .frame(height: height)
        .allowsHitTesting(false)
    }
}
