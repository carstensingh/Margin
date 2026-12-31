// Checks that the reading mediator delivers each message to every colleague but its sender.
import Foundation
import Testing
@testable import Margin

@MainActor
private final class RecordingColleague: ReadingColleague {
    var received: [ReadingMessage] = []

    func receive(_ message: ReadingMessage) {
        received.append(message)
    }
}

@MainActor
struct ReadingMediatorTests {
    @Test func aMessageReachesEveryColleagueButItsSender() {
        let mediator = ReadingMediator()
        let view = RecordingColleague()
        let reader = RecordingColleague()
        mediator.register(view)
        mediator.register(reader)
        mediator.register(reader)
        let id = HighlightID()
        mediator.send(.markTapped(id), from: view)
        mediator.send(.leftLanding)
        #expect(view.received == [.leftLanding])
        #expect(reader.received == [.markTapped(id), .leftLanding])
    }

    @Test func aColleagueThatIsGoneIsNotKeptAlive() {
        let mediator = ReadingMediator()
        weak var gone: RecordingColleague?
        do {
            let colleague = RecordingColleague()
            gone = colleague
            mediator.register(colleague)
        }
        #expect(gone == nil)
        mediator.send(.leftLanding)
    }

    @Test func aLinkBecomesAMentionTappedEventAndOtherLinksDoNot() throws {
        let adapter = ReferenceLinkAdapter()
        let mention = ReferenceMention(kind: .table, label: "Table II", pageIndex: 4)
        let link = try #require(adapter.link(for: mention))
        #expect(link.scheme == "margin-reference")
        #expect(adapter.event(for: link) == .mentionTapped(mention))
        #expect(adapter.event(for: try #require(URL(string: "https://example.com/table?label=Table%20II&page=4"))) == nil)
    }
}
