// Tests that ReaderLab paper IDs depend on both the file name and the file content.
import Foundation
import Testing
@testable import ReaderLab

@Suite final class LabDocumentLibraryTests {
    private let root: URL
    private let fixtures: [LabDocument]

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        fixtures = try LabDocumentLibrary.standard().bundledDocuments()
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private func library(_ name: String, holding fixture: LabDocument, as fileName: String) throws -> LabDocumentLibrary {
        let folder = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: fixture.url, to: folder.appendingPathComponent(fileName))
        return LabDocumentLibrary(fixturesFolder: folder, importsFolder: root.appendingPathComponent("Imports-\(name)", isDirectory: true))
    }

    @Test func bundledFixturesAllHaveDistinctIDs() throws {
        #expect(fixtures.count == 5)
        #expect(Set(fixtures.map(\.id)).count == 5)
    }

    @Test func sameNameWithDifferentContentGetsADifferentID() throws {
        try #require(fixtures.count >= 2)
        let first = try library("a", holding: fixtures[1], as: "paper.pdf").bundledDocuments()
        let second = try library("b", holding: fixtures[4], as: "paper.pdf").bundledDocuments()

        #expect(first.count == 1)
        #expect(second.count == 1)
        #expect(first.first?.name == second.first?.name)
        #expect(first.first?.id != second.first?.id)
    }

    @Test func sameNameAndContentKeepsTheSameID() throws {
        try #require(fixtures.count >= 2)
        let first = try library("a", holding: fixtures[4], as: "paper.pdf").bundledDocuments()
        let second = try library("b", holding: fixtures[4], as: "paper.pdf").bundledDocuments()
        let again = try library("c", holding: fixtures[4], as: "paper.pdf").bundledDocuments()

        #expect(first.first?.id != nil)
        #expect(first.first?.id == second.first?.id)
        #expect(first.first?.id == again.first?.id)
    }

    @Test func sameContentUnderAnotherNameGetsADifferentID() throws {
        try #require(fixtures.count >= 2)
        let first = try library("a", holding: fixtures[4], as: "paper.pdf").bundledDocuments()
        let second = try library("b", holding: fixtures[4], as: "renamed.pdf").bundledDocuments()

        #expect(first.first?.id != second.first?.id)
    }

    @Test func importedDocumentsFollowTheSameRule() throws {
        try #require(fixtures.count >= 2)
        let library = LabDocumentLibrary(fixturesFolder: nil, importsFolder: root.appendingPathComponent("Imports", isDirectory: true))

        let first = try library.importDocument(from: fixtures[4].url)
        let second = try library.importDocument(from: fixtures[4].url)
        let other = try library.importDocument(from: fixtures[1].url)

        #expect(first.id == second.id)
        #expect(first.id == fixtures[4].id)
        #expect(first.id != other.id)
        #expect(first.url != second.url)
    }
}
