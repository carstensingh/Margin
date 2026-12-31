// Checks which figure and table mentions the detector finds and how links round-trip.
import Foundation
import Testing
@testable import Margin

struct ReferenceMentionDetectorTests {
    private let detector = ReferenceMentionDetector()

    private func labels(_ text: String) -> [String] {
        detector.mentions(in: text, pageIndex: 0).map(\.mention.label)
    }

    @Test(arguments: [
        ("as shown in Figure 2.", ["Figure 2"]),
        ("see Fig. 4 and Table 1", ["Figure 4", "Table 1"]),
        ("see Fig 3 for details", ["Figure 3"]),
        ("Figs. 2 and 3 show", ["Figure 2", "Figure 3"]),
        ("Figures 1, 2 and 4", ["Figure 1", "Figure 2", "Figure 4"]),
        ("Tables 1–3 list", ["Table 1", "Table 3"]),
        ("(Table I)", ["Table I"]),
        ("surface (Figure 6a)", ["Figure 6"]),
        ("we figure 3 is enough, and a table 2 metres long", []),
        ("Fig. 2 and 3 other things", ["Figure 2", "Figure 3"])
    ])
    func mentionsAreFound(text: String, expected: [String]) {
        #expect(labels(text) == expected)
    }

    @Test func kindsFollowTheWord() {
        let found = detector.mentions(in: "Table 2 and Fig. 5", pageIndex: 3).map(\.mention)
        #expect(found == [
            ReferenceMention(kind: .table, label: "Table 2", pageIndex: 3),
            ReferenceMention(kind: .figure, label: "Figure 5", pageIndex: 3)
        ])
    }

    @Test func eachListedNumberGetsItsOwnRange() {
        let text = "Figs. 2 and 3 show"
        let ranges = detector.mentions(in: text, pageIndex: 0).map { String(text[$0.range]) }
        #expect(ranges == ["Figs. 2", "3"])
    }

    @Test func linksRoundTripThroughTheAttributedText() throws {
        let styled = detector.attributed("See Figure 2 and Table 1.", pageIndex: 7)
        let links = styled.runs.compactMap(\.link)
        #expect(links.count == 2)
        #expect(links.compactMap { ReferenceLinkAdapter().event(for: $0) }.map { event -> ReferenceMention in
            switch event { case .mentionTapped(let mention): mention }
        } == [
            ReferenceMention(kind: .figure, label: "Figure 2", pageIndex: 7),
            ReferenceMention(kind: .table, label: "Table 1", pageIndex: 7)
        ])
        #expect(ReferenceLinkAdapter().event(for: try #require(URL(string: "https://example.com/figure?label=Figure%202&page=1"))) == nil)
    }
}
