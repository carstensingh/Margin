// Mediator carrying reading view events to the reader's highlight menu, note sheet, popups and bookmark pill.
import Foundation

enum ReadingMessage: Equatable, Sendable {
    case markTapped(HighlightID)
    case cropTapped(ReadingCrop)
    case leftLanding
}

@MainActor
protocol ReadingColleague: AnyObject {
    func receive(_ message: ReadingMessage)
}

@MainActor
final class ReadingMediator {
    private struct Member {
        weak var colleague: (any ReadingColleague)?
    }

    private var members: [Member] = []

    func register(_ colleague: any ReadingColleague) {
        members.removeAll { $0.colleague == nil || $0.colleague === colleague }
        members.append(Member(colleague: colleague))
    }

    func send(_ message: ReadingMessage, from sender: (any ReadingColleague)? = nil) {
        for member in members {
            guard let colleague = member.colleague, colleague !== sender else { continue }
            colleague.receive(message)
        }
    }
}
