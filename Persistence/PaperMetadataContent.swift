// Tells whether looked-up metadata carries any field worth writing to a stored paper.
import Foundation

extension PaperMetadata {
    var providesAnything: Bool {
        !(title ?? "").isEmpty || !authors.isEmpty || !(journal ?? "").isEmpty || year != nil
    }
}
