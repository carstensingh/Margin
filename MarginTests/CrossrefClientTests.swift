// Tests for CrossrefClient: the exact request shape and the mapping of replies to CrossrefError.
import Foundation
import Testing
@testable import Margin

struct CrossrefClientTests {
    private let doi = "10.1002/ece3.7201"

    private func client(_ stub: AnyClass) -> CrossrefClient {
        CrossrefClient(userAgent: CrossrefClient.userAgent(version: "0.1.0"), protocolClasses: [stub])
    }

    @Test func userAgentIsTheAppNameVersionAndPlatformOnly() {
        #expect(CrossrefClient.userAgent(version: "0.1.0") == "Margin/0.1.0 (iOS)")
    }

    @Test func theRequestIsOneBareGETWithOnlyTheUserAgent() async throws {
        let found = try await client(CrossrefOKStub.self).lookup(doi: doi)

        var requests = CrossrefOKStub.recorded.stream.makeAsyncIterator()
        let request = try #require(await requests.next())
        #expect(request.url?.absoluteString == "https://api.crossref.org/works/10.1002/ece3.7201")
        #expect(request.url?.query == nil)
        #expect(request.httpMethod == "GET")
        #expect(request.httpBody == nil)
        #expect(request.httpBodyStream == nil)
        #expect(request.allHTTPHeaderFields == ["User-Agent": "Margin/0.1.0 (iOS)"])
        #expect(found == PaperMetadata(
            title: "Seed dispersal by carnivores",
            authors: ["Ana Ruiz"],
            journal: "Ecology and Evolution",
            year: 2021,
            source: .crossref
        ))
    }

    @Test func aCancelledLookupThrowsCancellationNotOffline() async {
        let client = client(CrossrefSilentStub.self)
        let doi = doi
        let task = Task { try await client.lookup(doi: doi) }
        try? await Task.sleep(for: .milliseconds(100))
        task.cancel()

        let result = await task.result

        #expect(throws: CancellationError.self) { try result.get() }
    }

    @Test func notFoundMapsToNotFound() async {
        await #expect(throws: CrossrefError.notFound) {
            try await client(CrossrefNotFoundStub.self).lookup(doi: doi)
        }
    }

    @Test func rateLimitCarriesRetryAfterAndTheClientDoesNotHoldTheNextLookup() async {
        let limited = client(CrossrefRateLimitedStub.self)
        await #expect(throws: CrossrefError.rateLimited(retryAfter: 120)) {
            try await limited.lookup(doi: doi)
        }
        await #expect(throws: CrossrefError.rateLimited(retryAfter: 120)) {
            try await limited.lookup(doi: doi)
        }
    }

    @Test func serverErrorsAndOtherStatusesAreNeitherOfflineNorNotFound() async {
        await #expect(throws: CrossrefError.server(status: 503)) {
            try await client(CrossrefServerErrorStub.self).lookup(doi: doi)
        }
        await #expect(throws: CrossrefError.server(status: 403)) {
            try await client(CrossrefForbiddenStub.self).lookup(doi: doi)
        }
    }

    @Test func badJSONMapsToDecoding() async {
        await #expect(throws: CrossrefError.decoding) {
            try await client(CrossrefBadJSONStub.self).lookup(doi: doi)
        }
    }

    @Test func offlineAndTimeoutMapToOffline() async {
        await #expect(throws: CrossrefError.offline) {
            try await client(CrossrefOfflineStub.self).lookup(doi: doi)
        }
        await #expect(throws: CrossrefError.offline) {
            try await client(CrossrefTimeoutStub.self).lookup(doi: doi)
        }
    }

    @Test func aMalformedDOIIsRejectedBeforeAnyRequest() async {
        await #expect(throws: CrossrefError.invalidDOI) {
            try await client(CrossrefOfflineStub.self).lookup(doi: "kelp forests")
        }
    }
}
