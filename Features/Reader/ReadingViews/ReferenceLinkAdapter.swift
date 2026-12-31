// Adapter between margin-reference links in reflowed text and typed mention-tapped events.
import Foundation

enum ReadingLinkEvent: Equatable, Sendable {
    case mentionTapped(ReferenceMention)
}

struct ReferenceLinkAdapter: Sendable {
    private static let scheme = "margin-reference"

    func link(for mention: ReferenceMention) -> URL? {
        var components = URLComponents()
        components.scheme = Self.scheme
        components.host = mention.kind.rawValue
        components.queryItems = [
            URLQueryItem(name: "label", value: mention.label),
            URLQueryItem(name: "page", value: String(mention.pageIndex))
        ]
        return components.url
    }

    func event(for link: URL) -> ReadingLinkEvent? {
        guard
            link.scheme == Self.scheme,
            let components = URLComponents(url: link, resolvingAgainstBaseURL: false),
            let kind = ReferenceKind(rawValue: components.host ?? ""),
            let label = components.queryItems?.first(where: { $0.name == "label" })?.value,
            let page = components.queryItems?.first(where: { $0.name == "page" })?.value.flatMap(Int.init)
        else { return nil }
        return .mentionTapped(ReferenceMention(kind: kind, label: label, pageIndex: page))
    }
}
