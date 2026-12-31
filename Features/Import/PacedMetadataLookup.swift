// Decorator for import lookups: after a rate limit, waits the stated time before the next lookup.
import Foundation

actor PacedMetadataLookup: MetadataLookup {
    private let lookup: any MetadataLookup
    private let sleep: @Sendable (Duration) async throws -> Void
    private let clock = ContinuousClock()
    private var blockedUntil: ContinuousClock.Instant?

    init(
        lookup: any MetadataLookup,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.lookup = lookup
        self.sleep = sleep
    }

    func lookup(doi: String) async throws -> PaperMetadata {
        try await waitOutRateLimit()
        do {
            return try await lookup.lookup(doi: doi)
        } catch CrossrefError.rateLimited(let retryAfter) {
            if let retryAfter, retryAfter > 0 {
                blockedUntil = clock.now.advanced(by: .seconds(retryAfter))
            }
            throw CrossrefError.rateLimited(retryAfter: retryAfter)
        }
    }

    private func waitOutRateLimit() async throws {
        while let until = blockedUntil {
            let remaining = clock.now.duration(to: until)
            guard remaining > .zero else {
                blockedUntil = nil
                return
            }
            try await sleep(remaining)
            if blockedUntil == until {
                blockedUntil = nil
            }
        }
    }
}
