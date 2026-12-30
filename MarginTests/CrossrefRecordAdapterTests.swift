// Tests for CrossrefRecordAdapter against fixture work records.
import Foundation
import Testing
@testable import Margin

struct CrossrefRecordAdapterTests {
    private func metadata(_ json: String) throws -> PaperMetadata {
        let work = try JSONDecoder().decode(CrossrefWork.self, from: Data(json.utf8))
        return CrossrefRecordAdapter().metadata(from: work)
    }

    @Test func oneAuthor() throws {
        let found = try metadata("""
        {"title":["Lee-Yang Circle Theorem"],"author":[{"given":"D.-Z.","family":"Liu"}],
         "container-title":["Annals"],"issued":{"date-parts":[[2026,12,4]]}}
        """)
        #expect(found == PaperMetadata(
            title: "Lee-Yang Circle Theorem", authors: ["D.-Z. Liu"], journal: "Annals", year: 2026, source: .crossref
        ))
    }

    @Test func manyAuthorsKeepTheirOrderAndGroupNames() throws {
        let found = try metadata("""
        {"title":["Quantum arbitrary waveform generator"],
         "author":[{"given":"Kan","family":"Takase"},{"family":"Kawasaki"},{"name":"The OPO Collaboration"},{}],
         "container-title":["Science Advances"],"issued":{"date-parts":[[2022,10]]}}
        """)
        #expect(found.authors == ["Kan Takase", "Kawasaki", "The OPO Collaboration"])
        #expect(found.year == 2022)
    }

    @Test func missingContainerTitleLeavesTheJournalEmpty() throws {
        let found = try metadata("""
        {"title":["A preprint"],"author":[{"given":"A.","family":"Raper"}],"issued":{"date-parts":[[1966]]}}
        """)
        #expect(found.journal == nil)
        #expect(found.title == "A preprint")
    }

    @Test func issuedWithYearOnlyOrNothing() throws {
        #expect(try metadata(#"{"title":["T"],"issued":{"date-parts":[[1966]]}}"#).year == 1966)
        #expect(try metadata(#"{"title":["T"],"issued":{"date-parts":[[null]]}}"#).year == nil)
        #expect(try metadata(#"{"title":["T"]}"#).year == nil)
    }

    @Test func theTitleArrayGivesItsFirstTextWithoutMarkup() throws {
        let found = try metadata("""
        {"title":["", "Thermal tolerance of <i>Ecklonia\\n radiata</i>", "Second title"],"container-title":[]}
        """)
        #expect(found.title == "Thermal tolerance of Ecklonia radiata")
        #expect(found.journal == nil)
        #expect(found.authors.isEmpty)
        #expect(found.source == .crossref)
    }
}
