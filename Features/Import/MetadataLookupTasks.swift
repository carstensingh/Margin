// Owns the background Crossref lookup task of each imported paper so it can be cancelled.
import Foundation

actor MetadataLookupTasks {
    private struct Entry {
        let token: UUID
        let task: Task<Void, Never>
    }

    private var entries: [PaperID: Entry] = [:]

    func start(for id: PaperID, _ operation: @escaping @Sendable () async -> Void) {
        entries[id]?.task.cancel()
        let token = UUID()
        let task = Task { [weak self] in
            await operation()
            await self?.finish(id, token)
        }
        entries[id] = Entry(token: token, task: task)
    }

    func cancel(_ id: PaperID) {
        entries.removeValue(forKey: id)?.task.cancel()
    }

    private func finish(_ id: PaperID, _ token: UUID) {
        guard entries[id]?.token == token else { return }
        entries[id] = nil
    }
}
