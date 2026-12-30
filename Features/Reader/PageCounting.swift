// Seam through which the reader learns a paper's page count without opening the PDF itself.
import Foundation

protocol PageCounting: Sendable {
    func pageCount(of url: URL) async -> Int?
}

extension PageImageRenderer: PageCounting {}
