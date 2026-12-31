// Checks that reflowed paragraphs and captions are laid out on the designed line heights.
import Testing
import UIKit
@testable import Margin

@MainActor
struct ReflowedLineHeightTests {
    private let words = Array(repeating: "Kelp canopy loss was followed by a threefold rise in urchin density.", count: 6).joined(separator: " ")

    private func lines(_ text: NSAttributedString) -> [CGRect] {
        let view = ReflowedMarkTextView()
        view.isScrollEnabled = false
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.attributedText = text
        let size = view.sizeThatFits(CGSize(width: 346, height: CGFloat.greatestFiniteMagnitude))
        view.frame = CGRect(origin: .zero, size: size)
        view.layoutIfNeeded()
        let rects = view.lineRects(for: NSRange(location: 0, length: text.length))
        #expect(abs(size.height - CGFloat(rects.count) * (rects.first?.height ?? 0)) < 1)
        return rects
    }

    @Test func bodyLinesAreTwentyEightPointsApart() {
        let text = ReflowedParagraphText.make(words, links: [], raised: [], scripts: [ScriptRun(range: 5..<9, kind: .superscript), ScriptRun(range: 80..<84, kind: .subscript)], scale: 1, line: 28)
        let rects = lines(text)
        #expect(rects.count > 3)
        for (upper, lower) in zip(rects, rects.dropFirst()) {
            #expect(abs(lower.minY - upper.minY - 28) < 0.01)
        }
    }

    @Test func captionLinesAreTwentyThreePointsApart() {
        let text = ReflowedParagraphText.make(words, links: [], raised: [], scripts: [], scale: 1, line: 23, size: ReadingStyle.quoteSize, style: .callout)
        let rects = lines(text)
        #expect(rects.count > 3)
        for (upper, lower) in zip(rects, rects.dropFirst()) {
            #expect(abs(lower.minY - upper.minY - 23) < 0.01)
        }
    }
}
