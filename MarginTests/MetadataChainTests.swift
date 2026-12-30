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
        title: String? = "Kelp barrens manuscript"
    ) async throws -> PaperSnapshot {
        try await environment.importSample(named: name, title: title, text: "Kelp https://doi.org/\(doi)")
    }

    @Test func crossrefWinsWhenTheLookupSucceeds() async throws {
        let environment = try LibraryTestEnvironment()
        await environment.lookup.script(.success(.kelp))

        let paper = try await importDOIPaper(environment)

        #expect(await environment.lookup.dois == [doi])
        #expect(paper.title == "Kelp forest collapse and urchin barrens")
        #expect(paper.authors == ["Scott D. Ling", "Craig R. Johnson"])
        #expect(paper.journal == "Nature")
        #expect(paper.year == 2024)
        #expect(paper.doi == doi)
        #expect(paper.metadataSource == .crossref)
    }

    @Test(arguments: [
        CrossrefError.offline, .notFound, .rateLimited(retryAfter: 30), .decoding, .invalidDOI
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
        let paper = try await importDOIPaper(environment)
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

        let paper = try await environment.paper(id)
        #expect(paper.doi?.lowercased() == doi?.lowercased())
        #expect(paper.metadataSource == .pdfAttributes || paper.metadataSource == .fileName)
        #expect(!paper.title.isEmpty)
        #expect(await environment.lookup.dois.map { $0.lowercased() } == [doi].compactMap { $0?.lowercased() })
    }
}
