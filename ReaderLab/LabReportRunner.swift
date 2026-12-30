// Runs every bundled fixture through both extractors and the caching proxy and writes a JSON report.
import Foundation

struct LabStepError: Codable, Sendable, Equatable {
    var step: String
    var message: String
}

struct LabPageReport: Codable, Sendable {
    var pageIndex: Int
    var hasTextLayer: Bool?
    var pdfKitMilliseconds: Double?
    var visionMilliseconds: Double?
    var chainSource: String?
    var firstMilliseconds: Double?
    var cachedMilliseconds: Double?
    var pdfKitBlocks: [TextBlock]
    var visionBlocks: [TextBlock]
    var errors: [LabStepError]
}

struct LabDocumentReport: Codable, Sendable {
    var name: String
    var pageCount: Int
    var pages: [LabPageReport]
}

struct LabReport: Codable, Sendable {
    var documents: [LabDocumentReport]
    var finished: Bool
}

struct LabReportRunner: Sendable {
    let cache: CachingTextExtractor
    let library: LabDocumentLibrary
    let outputURL: URL
    private let reader = TextExtractionActor()

    private struct Measurement {
        var value: PageText?
        var milliseconds: Double
        var failure: LabStepError?
    }

    static func standardOutputURL() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("test1-report.json")
    }

    func run() async throws {
        try await cache.removeAll()
        var report = LabReport(documents: [], finished: false)
        for document in try library.bundledDocuments() {
            var pages: [LabPageReport] = []
            for page in 0..<document.pageCount {
                pages.append(await measure(page: page, of: document.documentHandle))
            }
            report.documents.append(LabDocumentReport(name: document.name, pageCount: document.pageCount, pages: pages))
            try write(report)
        }
        report.finished = true
        try write(report)
    }

    func measure(page: Int, of handle: DocumentHandle) async -> LabPageReport {
        let reader = reader
        let cache = cache
        var errors: [LabStepError] = []
        var hasTextLayer: Bool?
        do {
            hasTextLayer = try await reader.hasTextLayer(page: page, of: handle)
        } catch {
            errors.append(LabStepError(step: "textLayer", message: String(describing: error)))
        }
        let pdfKit = await timed("pdfKit") { try await reader.pdfKitText(page: page, of: handle) }
        let vision = await timed("vision") { try await reader.visionText(page: page, of: handle) }
        let first = await timed("chainFirst") { try await cache.extract(page: page, of: handle) }
        let cached = await timed("chainCached") { try await cache.extract(page: page, of: handle) }
        errors += [pdfKit, vision, first, cached].compactMap(\.failure)
        return LabPageReport(
            pageIndex: page,
            hasTextLayer: hasTextLayer,
            pdfKitMilliseconds: pdfKit.value == nil ? nil : pdfKit.milliseconds,
            visionMilliseconds: vision.value == nil ? nil : vision.milliseconds,
            chainSource: first.value?.source.rawValue,
            firstMilliseconds: first.value == nil ? nil : first.milliseconds,
            cachedMilliseconds: cached.value == nil ? nil : cached.milliseconds,
            pdfKitBlocks: pdfKit.value?.blocks ?? [],
            visionBlocks: vision.value?.blocks ?? [],
            errors: errors
        )
    }

    private func timed(_ step: String, _ work: @Sendable () async throws -> PageText) async -> Measurement {
        let clock = ContinuousClock()
        let start = clock.now
        var value: PageText?
        var failure: LabStepError?
        do {
            value = try await work()
        } catch {
            failure = LabStepError(step: step, message: String(describing: error))
        }
        let elapsed = start.duration(to: clock.now).components
        return Measurement(
            value: value,
            milliseconds: Double(elapsed.seconds) * 1_000 + Double(elapsed.attoseconds) / 1e15,
            failure: failure
        )
    }

    private func write(_ report: LabReport) throws {
        try JSONEncoder().encode(report).write(to: outputURL, options: .atomic)
    }
}
