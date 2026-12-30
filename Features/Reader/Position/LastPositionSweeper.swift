// Observer that forgets a paper's stored last position when the paper stream reports its deletion.
import Foundation

struct LastPositionSweeper: Sendable {
    let papers: any PaperRepository
    let lastPositions: any LastPositionStoring

    func run() async {
        for await change in papers.changes {
            if case .deleted(let id) = change {
                lastPositions.forget(PaperID(id))
            }
        }
    }
}
