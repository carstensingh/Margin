// One page's extraction result in ReaderLab: which extractor answered and how long it took.
import Foundation

struct PageTiming: Sendable, Equatable, Identifiable {
    enum Outcome: Sendable, Equatable {
        case extracted(TextSource)
        case failed
    }

    var pageIndex: Int
    var outcome: Outcome
    var milliseconds: Double

    var id: Int { pageIndex }

    var pageLabel: String {
        "Page \(pageIndex + 1)"
    }

    var sourceLabel: String {
        switch outcome {
        case .extracted(.pdfKit): "PDFKit"
        case .extracted(.vision): "Vision"
        case .failed: "Failed"
        }
    }

    var timeLabel: String {
        milliseconds < 10 ? String(format: "%.1f ms", milliseconds) : String(format: "%.0f ms", milliseconds)
    }
}
