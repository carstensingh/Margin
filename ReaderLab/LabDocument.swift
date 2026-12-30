// A PDF that ReaderLab can open, with the page count read when it was listed.
import Foundation

struct LabDocument: Sendable, Hashable, Identifiable {
    let id: PaperID
    var name: String
    var url: URL
    var pageCount: Int

    var paperHandle: PaperHandle {
        PaperHandle(id: id, fileURL: url, pageCount: pageCount)
    }

    var documentHandle: DocumentHandle {
        DocumentHandle(paperID: id, fileURL: url)
    }
}
