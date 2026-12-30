// Test support that writes small text or blank PDFs with chosen attributes to temporary files.
import Foundation
import UIKit

enum SamplePDF {
    static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("sample-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func write(
        named name: String = "sample.pdf",
        title: String? = nil,
        author: String? = nil,
        subject: String? = nil,
        text: String? = "Kelp forests and urchin barrens",
        pages: Int = 1,
        in folder: URL? = nil
    ) throws -> URL {
        let url = try (folder ?? SamplePDF.folder()).appendingPathComponent(name)
        let format = UIGraphicsPDFRendererFormat()
        var info: [String: Any] = [:]
        if let title { info[kCGPDFContextTitle as String] = title }
        if let author { info[kCGPDFContextAuthor as String] = author }
        if let subject { info[kCGPDFContextSubject as String] = subject }
        format.documentInfo = info
        let bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let data = UIGraphicsPDFRenderer(bounds: bounds, format: format).pdfData { context in
            for page in 0..<pages {
                context.beginPage()
                if let text {
                    let lines = "\(text), page \(page + 1)".components(separatedBy: "\n")
                    for (row, line) in lines.enumerated() {
                        (line as NSString).draw(
                            at: CGPoint(x: 72, y: 72 + 24 * row),
                            withAttributes: [.font: UIFont.systemFont(ofSize: 14)]
                        )
                    }
                }
            }
        }
        try data.write(to: url)
        return url
    }

    static func writeGarbage(named name: String, in folder: URL? = nil) throws -> URL {
        let url = try (folder ?? SamplePDF.folder()).appendingPathComponent(name)
        try Data("not a real document".utf8).write(to: url)
        return url
    }
}
