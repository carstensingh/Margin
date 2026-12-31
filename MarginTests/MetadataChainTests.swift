// Tests for the metadata source chain on import and for Find Information from DOI.
import Foundation
import Testing
@testable import Margin

@MainActor
struct MetadataChainTests {
    private let doi = "10.1038/s41586-024-07123-4"

    private func importDOIPaper(
        _ environment: LibraryTestEnvironment,
        named name: String = "ling-kelp-2024.pdf",
        title: String? = "Kelp barrens manuscript",
        source: MetadataSource? = nil
    ) async throws -> PaperSnapshot {
        let paper = try await environment.importSample(named: name, title: title, text: "Kelp https://doi.org/\(doi)")
        try await environment.lookedUp()
        guard let source else { return paper }
        return try await environment.paper(paper.id) { $0.metadataSource == source }
    }

    @Test func crossrefWinsWhenTheLookupSucceeds() async throws {
        let environment = try LibraryTestEnvironment()
        await environment.lookup.script(.success(.kelp))

        let paper = try await importDOIPaper(environment, source: .crossref)

        #expect(await environment.lookup.dois == [doi])
        #expect(paper.title == "Kelp forest collapse and urchin barrens")
        #expect(paper.authors == ["Scott D. Ling", "Craig R. Johnson"])
        #expect(paper.journal == "Nature")
        #expect(paper.year == 2024)
        #expect(paper.doi == doi)
        #expect(paper.metadataSource == .crossref)
    }

    @Test(arguments: [
        CrossrefError.offline, .notFound, .rateLimited(retryAfter: 30), .decoding, .invalidDOI, .server(status: 503)
    ])
    func pdfAttributesAreUsedWhenCrossrefFails(error: CrossrefError) async throws {
        let environment = try LibraryTestEnvironment()
        await environment.lookup.script(.failure(error))

        let paper = try await importDOIPaper(environment)

        #expect(paper.title == "Kelp barrens manuscript")
        #expect(paper.metadataSource == .pdfAttributes)
        #expect(paper.doi == doi)
        #expect(paper.journal == nil)
    }

    @Test func theFileNameIsUsedOfflineWhenThePDFHasNoTitle() async throws {
        let environment = try LibraryTestEnvironment()

        let paper = try await importDOIPaper(environment, title: nil)

        #expect(paper.title == "ling-kelp-2024")
        #expect(paper.metadataSource == .fileName)
        #expect(paper.doi == doi)
    }

    @Test func aPaperWithoutADOIIsNeverLookedUp() async throws {
        let environment = try LibraryTestEnvironment()
        await environment.lookup.script(.success(.kelp))

        let paper = try await environment.importSample(title: "Kelp collapse")

        #expect(await environment.lookup.dois.isEmpty)
        #expect(paper.doi == nil)
        #expect(paper.metadataSource == .pdfAttributes)
    }

    @Test func aCrossrefRecordWithoutATitleFallsThrough() async throws {
        let environment = try LibraryTestEnvironment()
        var untitled = PaperMetadata.kelp
        untitled.title = nil
        await environment.lookup.script(.success(untitled))

        let paper = try await importDOIPaper(environment)

        #expect(paper.metadataSource == .pdfAttributes)
        #expect(paper.title == "Kelp barrens manuscript")
    }

    @Test func findInformationFillsAFallbackPaperFromCrossref() async throws {
        let environment = try LibraryTestEnvironment()
        let paper = try await importDOIPaper(environment)
        let model = environment.coordinator.makePaperInfoModel(for: paper.id)
        await model.reload()
        #expect(model.showsFindInformation)
        #expect(model.canFindInformation)

        await environment.lookup.script(.success(.kelp))
        await model.findInformation()

        #expect(model.paper?.metadataSource == .crossref)
        #expect(model.paper?.title == "Kelp forest collapse and urchin barrens")
        #expect(model.paper?.journal == "Nature")
        #expect(!model.isFindingInformation)
        #expect(!model.showsFileName)
    }

    @Test func findInformationLeavesThePaperAsItWasWhenCrossrefFails() async throws {
        let environment = try LibraryTestEnvironment()
        await environment.lookup.script(.success(.kelp))
        let paper = try await importDOIPaper(environment, source: .crossref)
        let model = environment.coordinator.makePaperInfoModel(for: paper.id)
        await model.reload()

        await environment.lookup.script(.failure(.offline))
        await model.findInformation()

        #expect(await environment.lookup.dois.count == 2)
        #expect(model.paper == paper)
    }

    @Test func editedFieldsAreNeverOverwrittenByFindInformation() async throws {
        let environment = try LibraryTestEnvironment()
        let paper = try await importDOIPaper(environment)
        let model = environment.coordinator.makePaperInfoModel(for: paper.id)
        await model.reload()
        model.edit(.journal)
        let editor = try #require(model.editor)
        editor.text = "My reading list"
        await model.save(editor)
        #expect(model.paper?.metadataSource == .edited)
        #expect(!model.showsFindInformation)

        await environment.lookup.script(.success(.kelp))
        await model.findInformation()
        try await environment.repositories.papers.update(paper.id, .metadata(.kelp))
        await model.reload()

        #expect(await environment.lookup.dois.count == 1)
        #expect(model.paper?.journal == "My reading list")
        #expect(model.paper?.title == "Kelp barrens manuscript")
        #expect(model.paper?.metadataSource == .edited)
    }

    @Test func aDOIEnteredByHandKeepsTheSourceAndEnablesFindInformation() async throws {
        let environment = try LibraryTestEnvironment()
        let paper = try await environment.importSample(named: "scan-0042.pdf")
        let model = environment.coordinator.makePaperInfoModel(for: paper.id)
        await model.reload()
        model.edit(.doi)
        let editor = try #require(model.editor)
        editor.text = " \(doi) "
        await model.save(editor)

        #expect(model.paper?.doi == doi)
        #expect(model.paper?.metadataSource == .fileName)
        #expect(model.canFindInformation)

        await environment.lookup.script(.success(.kelp))
        await model.findInformation()

        #expect(await environment.lookup.dois == [doi])
        #expect(model.paper?.metadataSource == .crossref)
        #expect(model.paper?.title == "Kelp forest collapse and urchin barrens")
    }

    @Test func findInformationIsDimmedWithoutADOI() async throws {
        let environment = try LibraryTestEnvironment()
        let paper = try await environment.importSample()
        let model = environment.coordinator.makePaperInfoModel(for: paper.id)
        await model.reload()

        #expect(model.showsFindInformation)
        #expect(!model.canFindInformation)
        await model.findInformation()
        #expect(await environment.lookup.dois.isEmpty)
    }

    @Test func importReturnsBeforeTheLookupAndAppliesItAfterwards() async throws {
        let environment = try LibraryTestEnvironment()
        await environment.lookup.script(.success(.kelp))
        await environment.lookup.hold()

        let inserted = try await importDOIPaper(environment, title: "Kelp draft")
        try await environment.lookedUp()

        #expect(inserted.title == "Kelp draft")
        #expect(inserted.doi == doi)
        #expect(inserted.metadataSource == .pdfAttributes)
        await environment.lookup.release()
        let paper = try await environment.paper(inserted.id) { $0.metadataSource == .crossref }
        #expect(paper.title == "Kelp forest collapse and urchin barrens")
        #expect(paper.journal == "Nature")
    }

    @Test func anEditDuringTheLookupIsKeptAndUntouchedFieldsAreFilled() async throws {
        let environment = try LibraryTestEnvironment()
        await environment.lookup.script(.success(.kelp))
        await environment.lookup.hold()
        let inserted = try await importDOIPaper(environment, title: "Kelp draft")
        try await environment.lookedUp()
        let model = PaperInfoViewModel(paperID: inserted.id, services: environment.services, coordinator: environment.coordinator)
        await model.reload()
        model.edit(.journal)
        let editor = try #require(model.editor)
        editor.text = "Marine Ecology"
        await model.save(editor)

        await environment.lookup.release()

        let paper = try await environment.paper(inserted.id) { $0.year == 2024 }
        #expect(paper.journal == "Marine Ecology")
        #expect(paper.title == "Kelp forest collapse and urchin barrens")
        #expect(paper.authors == ["Scott D. Ling", "Craig R. Johnson"])
        #expect(paper.metadataSource == .edited)
    }

    @Test func aDOIChangedDuringTheLookupDropsTheOldResult() async throws {
        let environment = try LibraryTestEnvironment()
        await environment.lookup.script(.success(.kelp))
        await environment.lookup.hold()
        let inserted = try await importDOIPaper(environment, title: "Kelp draft")
        try await environment.lookedUp()
        let model = PaperInfoViewModel(paperID: inserted.id, services: environment.services, coordinator: environment.coordinator)
        await model.reload()
        model.edit(.doi)
        let editor = try #require(model.editor)
        editor.text = "https://doi.org/10.1111/gcb.1."
        await model.save(editor)

        await environment.lookup.release()
        try await Task.sleep(for: .milliseconds(200))

        let paper = try await environment.paper(inserted.id)
        #expect(paper.doi == "10.1111/gcb.1")
        #expect(paper.title == "Kelp draft")
        #expect(paper.metadataSource == .pdfAttributes)
    }

    @Test func aLookupTaskIsCancelledOnRemovalAndWhenThePaperIsStartedAgain() async {
        let tasks = MetadataLookupTasks()
        let id = PaperID()
        let (events, continuation) = AsyncStream<String>.makeStream()
        let waiting: @Sendable (String) async -> Void = { name in
            do {
                try await Task.sleep(for: .seconds(30))
                continuation.yield("\(name) finished")
            } catch {
                continuation.yield("\(name) cancelled")
            }
        }
        var seen = events.makeAsyncIterator()

        await tasks.start(for: id) { await waiting("first") }
        await tasks.cancel(id)
        #expect(await seen.next() == "first cancelled")

        await tasks.start(for: id) { await waiting("second") }
        await tasks.start(for: id) { continuation.yield("third ran") }
        let rest = await [seen.next(), seen.next()]
        #expect(rest.contains("second cancelled"))
        #expect(rest.contains("third ran"))
    }

    @Test func afterARateLimitTheImportLookupWaitsBeforeTheNextOne() async throws {
        let lookup = RecordingMetadataLookup()
        let (slept, continuation) = AsyncStream<Duration>.makeStream()
        let paced = PacedMetadataLookup(lookup: lookup) { continuation.yield($0) }
        await lookup.script(.failure(.rateLimited(retryAfter: 30)))
        await #expect(throws: CrossrefError.rateLimited(retryAfter: 30)) {
            try await paced.lookup(doi: "10.1000/first")
        }
        await lookup.script(.success(.kelp))

        let found = try await paced.lookup(doi: "10.1000/second")

        var waits = slept.makeAsyncIterator()
        let waited = try #require(await waits.next())
        #expect(waited > .seconds(29))
        #expect(waited <= .seconds(30))
        #expect(found == .kelp)
        #expect(await lookup.dois == ["10.1000/first", "10.1000/second"])
    }

    @Test(arguments: [
        ("01-two-column-ecology", "10.1002/ece3.7201"),
        ("03-two-column-social-science", "10.3389/fpsyg.2022.909558"),
        ("05-scanned-medicine", nil)
    ] as [(String, String?)])
    func fixturePDFsImportOfflineWithAFallbackSource(name: String, doi: String?) async throws {
        let environment = try LibraryTestEnvironment()
        let bundle = try #require(Bundle(identifier: "com.carstensingh.margin.tests"))
        let source = try #require(bundle.url(forResource: name, withExtension: "pdf", subdirectory: "PDFs"))
        let copy = try SamplePDF.folder().appendingPathComponent("\(name).pdf")
        try FileManager.default.copyItem(at: source, to: copy)

        let id = try await environment.services.importer.importFile(at: copy, to: [])

        if doi != nil {
            try await environment.lookedUp()
        }
        let paper = try await environment.paper(id)
        #expect(paper.doi?.lowercased() == doi?.lowercased())
        #expect(paper.metadataSource == .pdfAttributes || paper.metadataSource == .fileName)
        #expect(!paper.title.isEmpty)
        #expect(await environment.lookup.dois.map { $0.lowercased() } == [doi].compactMap { $0?.lowercased() })
    }
}
