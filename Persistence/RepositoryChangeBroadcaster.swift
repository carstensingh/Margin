// Observer subject that fans repository change events out to every subscribed AsyncStream.
import Foundation
import Synchronization

final class RepositoryChangeBroadcaster: Sendable {
    private let continuations = Mutex<[UUID: AsyncStream<RepositoryChange>.Continuation]>([:])

    func stream() -> AsyncStream<RepositoryChange> {
        let token = UUID()
        let (stream, continuation) = AsyncStream<RepositoryChange>.makeStream()
        continuations.withLock { $0[token] = continuation }
        continuation.onTermination = { [weak self] _ in
            self?.continuations.withLock { $0[token] = nil }
        }
        return stream
    }

    func send(_ change: RepositoryChange) {
        let subscribers = continuations.withLock { Array($0.values) }
        for subscriber in subscribers {
            subscriber.yield(change)
        }
    }
}
