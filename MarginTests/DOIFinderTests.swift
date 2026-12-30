// Tests for the DOI finder chain: attributes first, then first-page text, never a false DOI.
import Foundation
import Testing
@testable import Margin

struct DOIFinderTests {
    private func handle(_ url: URL) -> DocumentHandle {
        DocumentHandle(paperID: PaperID(), fileURL: url)
    }

    @Test func plainAndPrefixedDOIsAreFound() {
        #expect(DOIPattern.firstDOI(in: "doi: 10.1002/ece3.7201.") == "10.1002/ece3.7201")
        #expect(DOIPattern.firstDOI(in: "DOI 10.1126/sciadv.add4019, received") == "10.1126/sciadv.add4019")
        #expect(DOIPattern.firstDOI(in: "(doi:10.3389/fpsyg.2022.909558)") == "10.3389/fpsyg.2022.909558")
        #expect(DOIPattern.firstDOI(in: "10.1016/S0140-6736(05)12345-6") == "10.1016/S0140-6736(05)12345-6")
    }

    @Test func doiOrgURLsAreFound() {
        #expect(DOIPattern.firstDOI(in: "https://doi.org/10.1002/ece3.7201") == "10.1002/ece3.7201")
        #expect(DOIPattern.firstDOI(in: "see http://dx.doi.org/10.48550/arXiv.2612.44175;") == "10.48550/arXiv.2612.44175")
        #expect(DOIPattern.firstDOI(in: "https://doi.org/10.1002%2Fece3.7201") == "10.1002/ece3.7201")
    }

    @Test func lineWrappedDOIsAreJoined() {
        #expect(DOIPattern.firstDOI(in: "https://doi.org/10.1038/s41586-024-\n07123-4 Published") == "10.1038/s41586-024-07123-4")
        #expect(DOIPattern.firstDOI(in: "doi: 10.3389/\n  fpsyg.2022.909558\nFrontiers") == "10.3389/fpsyg.2022.909558")
        #expect(DOIPattern.firstDOI(in: "doi: 10.1002/ece3.7201\nReceived 4 May") == "10.1002/ece3.7201")
    }

    @Test func aDOIEndingASentenceAtALineEndStopsThere() {
        #expect(DOIPattern.firstDOI(in: "Available at 10.1002/ece3.7201.\nSeeds were collected") == "10.1002/ece3.7201")
        #expect(DOIPattern.firstDOI(in: "doi: 10.1002/ece3.7201. \nReceived 4 May") == "10.1002/ece3.7201")
    }

    @Test func aWrappedDOIWithASpaceBeforeTheBreakIsJoined() {
        #expect(DOIPattern.firstDOI(in: "https://doi.org/10.3389/ \nfpsyg.2022.909558 Frontiers") == "10.3389/fpsyg.2022.909558")
        #expect(DOIPattern.firstDOI(in: "doi 10.1016/j.cub-\t\n2021.01.001") == "10.1016/j.cub-2021.01.001")
    }

    @Test(arguments: [
        "https://doi.org/10.1002/ece3.7201", "http://dx.doi.org/10.1002/ece3.7201", "doi:10.1002/ece3.7201",
        "DOI: 10.1002/ece3.7201.", "  10.1002/ ece3.7201\n", "10.1002/ece3.7201"
    ])
    func aHandEnteredDOIIsNormalized(text: String) {
        #expect(DOIPattern.normalized(text) == "10.1002/ece3.7201")
    }

    @Test func anEmptyHandEnteredDOIIsNone() {
        #expect(DOIPattern.normalized("  ") == nil)
        #expect(DOIPattern.normalized("doi:") == nil)
    }

    @Test func textWithoutADOIGivesNone() {
        #expect(DOIPattern.firstDOI(in: "Dose 10.5 mg/kg on 10.12.2024, ratio 110.1234/5") == nil)
        #expect(DOIPattern.firstDOI(in: "Volume 10. 1234/5678 pages") == nil)
        #expect(DOIPattern.firstDOI(in: "") == nil)
    }

    @Test func attributesWinOverFirstPageText() async throws {
        let url = try SamplePDF.write(subject: "doi:10.1002/ece3.7201", text: "https://doi.org/10.1126/sciadv.add4019")
        #expect(await MetadataChain.doiFinder().findDOI(in: handle(url)) == "10.1002/ece3.7201")
    }

    @Test func firstPageTextIsUsedWhenAttributesHaveNoDOI() async throws {
        let url = try SamplePDF.write(subject: "Marine ecology", text: "Kelp https://doi.org/10.1038/s41586-024-\n07123-4")
        #expect(await MetadataChain.doiFinder().findDOI(in: handle(url)) == "10.1038/s41586-024-07123-4")
    }

    @Test func aPDFWithoutADOIGivesNone() async throws {
        let url = try SamplePDF.write(title: "Kelp forests", text: "Urchin barrens cover 10.5 hectares")
        #expect(await MetadataChain.doiFinder().findDOI(in: handle(url)) == nil)
        let missing = handle(URL(filePath: "/nonexistent/paper.pdf"))
        #expect(await MetadataChain.doiFinder().findDOI(in: missing) == nil)
    }

    @Test(arguments: [
        ("01-two-column-ecology", "10.1002/ece3.7201"),
        ("02-two-column-physics", nil),
        ("03-two-column-social-science", "10.3389/fpsyg.2022.909558"),
        ("04-single-column-math", "10.48550/arXiv.2612.44175"),
        ("05-scanned-medicine", nil)
    ] as [(String, String?)])
    func fixturePDFsGiveTheirDOI(name: String, expected: String?) async throws {
        let bundle = try #require(Bundle(identifier: "com.carstensingh.margin.tests"))
        let url = try #require(bundle.url(forResource: name, withExtension: "pdf", subdirectory: "PDFs"))
        #expect(await MetadataChain.doiFinder().findDOI(in: handle(url))?.lowercased() == expected?.lowercased())
    }
}
