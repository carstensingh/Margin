// Last metadata chain handler: names a paper after its file so it is never nameless.
import Foundation

struct FileNameMetadataHandler: MetadataSourceHandler {
    let next: (any MetadataSourceHandler)? = nil

    func fill(_ draft: PaperDraft, document: OpenedDocument, doi: String?) async -> PaperDraft {
        var filled = draft
        if filled.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            filled.title = document.handle.fileURL.deletingPathExtension().lastPathComponent
        }
        filled.doi = doi ?? draft.doi
        filled.metadataSource = .fileName
        return filled
    }
}
