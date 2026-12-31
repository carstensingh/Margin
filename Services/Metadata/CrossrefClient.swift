// Facade over URLSession for the one network call: a Crossref work lookup by DOI.
import Foundation
import OSLog

actor CrossrefClient: MetadataLookup {
    private struct Envelope: Decodable {
        var message: CrossrefWork
    }

    private static let timeout: TimeInterval = 10
    private let session: URLSession
    private let userAgent: String
    private let adapter: any CrossrefRecordAdapting

    init(
        userAgent: String,
        adapter: any CrossrefRecordAdapting = CrossrefRecordAdapter(),
        protocolClasses: [AnyClass] = []
    ) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = CrossrefClient.timeout
        configuration.timeoutIntervalForResource = CrossrefClient.timeout
        configuration.waitsForConnectivity = false
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        if !protocolClasses.isEmpty {
            configuration.protocolClasses = protocolClasses
        }
        session = URLSession(configuration: configuration)
        self.userAgent = userAgent
        self.adapter = adapter
    }

    static func userAgent(version: String) -> String {
        "Margin/\(version) (iOS)"
    }

    func lookup(doi: String) async throws -> PaperMetadata {
        guard DOIPattern.isValid(doi), let url = CrossrefClient.url(for: doi) else {
            throw CrossrefError.invalidDOI
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled || Task.isCancelled {
                throw CancellationError()
            }
            throw CrossrefError.offline
        }
        guard let http = response as? HTTPURLResponse else {
            throw CrossrefError.decoding
        }
        switch http.statusCode {
        case 200:
            return try decode(data, doi: doi)
        case 429:
            let retryAfter = http.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init)
            throw CrossrefError.rateLimited(retryAfter: retryAfter)
        case 404:
            throw CrossrefError.notFound
        default:
            throw CrossrefError.server(status: http.statusCode)
        }
    }

    private static func url(for doi: String) -> URL? {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~/")
        guard let path = doi.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return URL(string: "https://api.crossref.org/works/\(path)")
    }

    private func decode(_ data: Data, doi: String) throws -> PaperMetadata {
        do {
            let envelope = try JSONDecoder().decode(Envelope.self, from: data)
            return adapter.metadata(from: envelope.message)
        } catch {
            Logger(subsystem: "com.carstensingh.margin", category: "metadata")
                .error("Crossref reply not decoded for DOI \(doi, privacy: .private)")
            throw CrossrefError.decoding
        }
    }
}
