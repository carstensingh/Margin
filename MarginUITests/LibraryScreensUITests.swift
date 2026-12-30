// Walks the Library, Shelf detail, Paper info, Import and Settings screens and attaches a screenshot of each.
import XCTest

final class LibraryScreensUITests: MarginUITestCase {
    private func backButton() -> XCUIElement {
        app.navigationBars.buttons.element(boundBy: 0)
    }

    private func row(_ start: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    func testLibraryLightAndContinueReading() {
        launch()
        shot("01 Library light")
        dump("01 Library tree")
        frames("01 Library frames", of: [
            "title": app.staticTexts["Library"],
            "settings": app.buttons["Settings"],
            "import": app.buttons["Import"],
            "shelfRow": row("Unshelved"),
            "firstCard": card(.scanned),
            "secondCard": card(.math)
        ])
        XCTAssertFalse(app.staticTexts["Continue reading"].exists, "Continue reading shown before any paper was opened")
        openReader(.math)
        _ = waitForParagraphs()
        closeReader()
        XCTAssertTrue(app.staticTexts["Continue reading"].waitForExistence(timeout: 10), "No Continue reading card after opening a paper")
        shot("01 Library with Continue reading")
        frames("01 Continue reading frames", of: [
            "label": app.staticTexts["Continue reading"],
            "card": app.buttons.matching(NSPredicate(format: "label CONTAINS 'Continue reading'")).firstMatch,
            "shelfRow": row("Unshelved")
        ])
    }

    func testLibraryDark() {
        launch(appearance: "dark")
        shot("01 Library dark")
        openMenu(of: .math)
        shot("01 Long press menu dark")
    }

    func testLongPressMenuAndRemoveConfirmation() {
        launch()
        openMenu(of: .math)
        shot("01 Long press menu")
        XCTAssertTrue(app.buttons["Move to shelf"].exists)
        XCTAssertTrue(app.buttons["Remove"].exists)
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["Remove this paper?"].waitForExistence(timeout: 10), "Remove confirmation title missing")
        shot("04c Remove confirmation from Library")
        dump("04c Remove confirmation tree")
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 5), "04c needs a separate Cancel")
        note("04c frames", "remove \(app.buttons["Remove"].frame) cancel \(app.buttons["Cancel"].frame)")
        app.buttons["Cancel"].tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(card(.math).waitForExistence(timeout: 5))
        openMenu(of: .math)
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["Remove this paper?"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        let confirm = app.sheets.buttons["Remove"].exists ? app.sheets.buttons["Remove"] : app.buttons.matching(NSPredicate(format: "label == 'Remove'")).allElementsBoundByIndex.last ?? app.buttons["Remove"]
        confirm.tap()
        XCTAssertTrue(card(.math).waitForNonExistence(timeout: 10), "Paper still shown after Remove")
        XCTAssertTrue(row("Unshelved, 4 papers").waitForExistence(timeout: 10))
        shot("01 Library after removing a paper")
    }

    private func pickSort(_ title: String) {
        let current = app.buttons.matching(NSPredicate(format: "label IN {'Date added', 'Title', 'Year'}")).allElementsBoundByIndex.min { $0.frame.minY < $1.frame.minY }
        current?.tap()
        Thread.sleep(forTimeInterval: 0.8)
        let items = app.buttons.matching(NSPredicate(format: "label == %@", title)).allElementsBoundByIndex.sorted { $0.frame.minY < $1.frame.minY }
        items.last?.tap()
        Thread.sleep(forTimeInterval: 0.8)
    }

    func testShelfDetailFiltersAndSort() {
        launch()
        row("Unshelved").tap()
        XCTAssertTrue(app.buttons["Unread"].waitForExistence(timeout: 10))
        shot("02 Shelf detail")
        dump("02 Shelf detail tree")
        frames("02 Shelf detail frames", of: [
            "unread": app.buttons["Unread"],
            "highlighted": app.buttons["Highlighted"],
            "sort": app.buttons["Date added"],
            "firstRow": app.cells.element(boundBy: 0),
            "secondRow": app.cells.element(boundBy: 1),
            "navTitle": app.navigationBars.staticTexts.firstMatch
        ])
        let all = app.cells.count
        XCTAssertEqual(all, 5)
        note("02 order by date added", app.cells.buttons.allElementsBoundByIndex.map { MarginUITestCase.start($0.label, 30) }.joined(separator: " | "))
        app.buttons["Unread"].tap()
        Thread.sleep(forTimeInterval: 0.8)
        shot("02 Shelf detail Unread on")
        note("02 unread count", "\(app.cells.count) of \(all)")
        app.buttons["Unread"].tap()
        app.buttons["Highlighted"].tap()
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertEqual(app.cells.count, 0, "Highlighted filter should hide papers without highlights")
        shot("02 Shelf detail no matches")
        app.buttons["Highlighted"].tap()
        pickSort("Title")
        pickSort("Date added")
        app.buttons["Date added"].tap()
        XCTAssertTrue(app.buttons["Title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Year"].exists)
        shot("02 Sort menu")
        app.buttons["Title"].tap()
        Thread.sleep(forTimeInterval: 0.8)
        let forward = app.cells.buttons.allElementsBoundByIndex.map { MarginUITestCase.start($0.label, 30) }
        note("02 order by title", forward.joined(separator: " | "))
        shot("02 Shelf detail sorted by title")
        app.buttons["Title"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        shot("02 Sort menu, Title chosen")
        let items = app.buttons.matching(NSPredicate(format: "label == 'Title'")).allElementsBoundByIndex.sorted { $0.frame.minY < $1.frame.minY }
        XCTAssertEqual(items.count, 2, "Expected the sort label and the menu item")
        items.last?.tap()
        Thread.sleep(forTimeInterval: 0.8)
        shot("02 Shelf detail, title picked again")
        let backward = app.cells.buttons.allElementsBoundByIndex.map { MarginUITestCase.start($0.label, 30) }
        note("02 order by title again", backward.joined(separator: " | "))
        XCTAssertEqual(backward, forward.reversed(), "Picking the current sort again should reverse it")
        app.cells.element(boundBy: 0).swipeLeft()
        XCTAssertTrue(app.buttons["Move"].waitForExistence(timeout: 5), "Swipe left shows no Move action")
        shot("02 Swipe actions")
        app.buttons["Move"].tap()
        XCTAssertTrue(app.staticTexts["Shelves"].waitForExistence(timeout: 10))
        shot("12e Move paper to shelves")
        app.buttons["Cancel"].tap()
        backButton().tap()
        row("Unshelved").tap()
        shot("02 Shelf detail reopened")
        XCTAssertTrue(app.buttons["Title"].waitForExistence(timeout: 10), "Sort choice was not remembered for the shelf")
        app.cells.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["Reading"].waitForExistence(timeout: 30), "Row tap did not open the reader")
        app.buttons["Back"].tap()
        shot("02 Shelf detail after the reader")
        XCTAssertTrue(app.buttons["Unread"].waitForExistence(timeout: 10), "Back from the reader should return to the shelf")
    }

    func testShelfLifecycle() {
        launch()
        app.buttons["Settings"].tap()
        row("Manage shelves").tap()
        XCTAssertTrue(app.buttons["New shelf"].waitForExistence(timeout: 10))
        shot("12 Manage shelves empty")
        app.buttons["New shelf"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        shot("12d New shelf")
        XCTAssertFalse(app.alerts.buttons["Add"].isEnabled, "Add should be dimmed while the name is empty")
        app.alerts.textFields.firstMatch.typeText("Marine ecology")
        app.alerts.buttons["Add"].tap()
        XCTAssertTrue(row("Marine ecology").waitForExistence(timeout: 5))
        app.buttons["New shelf"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        app.alerts.textFields.firstMatch.typeText("Statistics")
        app.alerts.buttons["Add"].tap()
        Thread.sleep(forTimeInterval: 0.8)
        shot("12 Manage shelves")
        dump("12 Manage shelves tree")
        app.buttons["Edit"].tap()
        Thread.sleep(forTimeInterval: 0.8)
        shot("12b Manage shelves reorder")
        app.buttons["Done"].tap()
        row("Statistics").tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        shot("12c Rename shelf")
        app.alerts.buttons["Cancel"].tap()
        backButton().tap()
        shot("11 Settings with two shelves")
        backButton().tap()
        XCTAssertTrue(row("Marine ecology, 0 papers").waitForExistence(timeout: 10), "New shelf row missing on the Library")
        shot("01 Library with empty shelves")
        openMenu(of: .ecology)
        app.buttons["Move to shelf"].tap()
        XCTAssertTrue(app.buttons["Marine ecology"].waitForExistence(timeout: 10))
        app.buttons["Marine ecology"].tap()
        shot("12e Move paper to shelves, one chosen")
        app.buttons["Done"].tap()
        XCTAssertTrue(row("Marine ecology, 1 paper").waitForExistence(timeout: 10), "Paper did not move to the shelf")
        shot("01 Library with a shelf")
        row("Marine ecology, 1 paper").tap()
        XCTAssertTrue(app.buttons["Shelf"].waitForExistence(timeout: 10), "Shelf menu button missing")
        shot("02 Shelf detail of a real shelf")
        app.cells.element(boundBy: 0).swipeLeft()
        XCTAssertTrue(app.buttons["Remove from shelf"].waitForExistence(timeout: 5))
        shot("02 Swipe actions on a real shelf")
        app.cells.element(boundBy: 0).swipeRight()
        app.buttons["Shelf"].tap()
        XCTAssertTrue(app.buttons["Rename"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Reorder"].exists)
        shot("02 Shelf menu")
        app.buttons["Delete shelf"].tap()
        XCTAssertTrue(app.staticTexts["Delete this shelf?"].waitForExistence(timeout: 5))
        shot("02 Delete shelf confirmation")
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["Library"].waitForExistence(timeout: 10), "Deleting the shelf should return to the Library")
        XCTAssertTrue(row("Unshelved, 5 papers").waitForExistence(timeout: 10), "Papers of a deleted shelf should be Unshelved")
        shot("01 Library after deleting the shelf")
    }

    func testPaperInfo() {
        launch()
        openMenu(of: .social)
        app.buttons["Paper info"].tap()
        XCTAssertTrue(app.buttons["Open"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        shot("04 Paper info")
        dump("04 Paper info tree")
        frames("04 Paper info frames", of: [
            "open": app.buttons["Open"],
            "highlights": row("Highlights"),
            "authors": row("Authors"),
            "journal": row("Journal"),
            "remove": app.buttons["Remove from library"],
            "edit": app.buttons["Edit"],
            "share": app.buttons["Share"]
        ])
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Find Information from DOI'")).firstMatch.exists, "DESIGN 04: Find Information from DOI row missing")
        XCTAssertFalse(row("Bookmark").exists, "Bookmark row shown for a paper without a bookmark")
        let doi = row("DOI")
        note("04 DOI row", doi.exists ? doi.label : "missing")
        if doi.exists, !doi.label.hasSuffix("Add") {
            app.buttons["Copy DOI"].tap()
            Thread.sleep(forTimeInterval: 0.4)
            shot("04 DOI row after copy")
            note("04 DOI row label after copy", doi.label)
            Thread.sleep(forTimeInterval: 2)
        }
        row("Authors").tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 10), "Field editor did not open")
        shot("04d Edit field, Authors")
        XCTAssertFalse(app.buttons["Save"].isEnabled, "Save should be dimmed until the text changes")
        app.buttons["Cancel"].tap()
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.buttons["New shelf"].waitForExistence(timeout: 10))
        shot("12e Shelf picker from Paper info")
        app.buttons["Cancel"].tap()
        app.buttons["Remove from library"].tap()
        XCTAssertTrue(app.staticTexts["Remove this paper?"].waitForExistence(timeout: 10), "04c title missing")
        shot("04c Remove confirmation")
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 5), "04c needs a separate Cancel")
        app.buttons["Cancel"].tap()
        Thread.sleep(forTimeInterval: 1)
        app.buttons["Open"].tap()
        XCTAssertTrue(app.buttons["Reading"].waitForExistence(timeout: 30), "Open did not push the reader")
        _ = waitForParagraphs()
        readerSwipeUp(2)
        bookmarkButtons.first?.tap()
        Thread.sleep(forTimeInterval: 1)
        app.buttons["Back"].tap()
        XCTAssertTrue(app.buttons["Open"].waitForExistence(timeout: 10), "Back from the reader should return to Paper info")
        XCTAssertTrue(row("Bookmark").waitForExistence(timeout: 5), "Bookmark row missing after a bookmark was placed")
        shot("04 Paper info with bookmark")
    }

    func testRemoveFromPaperInfo() {
        launch()
        openMenu(of: .math)
        app.buttons["Paper info"].tap()
        XCTAssertTrue(app.buttons["Open"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        app.buttons["Remove from library"].tap()
        Thread.sleep(forTimeInterval: 2)
        shot("04c Remove confirmation from Paper info")
        dump("04c from Paper info tree")
        XCTAssertTrue(app.staticTexts["Remove this paper?"].exists, "Remove from library shows no confirmation on Paper info")
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Remove'")).firstMatch
        if confirm.exists { confirm.tap() }
        XCTAssertTrue(app.staticTexts["Library"].waitForExistence(timeout: 10), "Removing from Paper info should return to the Library")
        XCTAssertTrue(card(.math).waitForNonExistence(timeout: 10), "Paper still in the Library after removal from Paper info")
        shot("01 Library after removal from Paper info")
    }

    func testPaperInfoFallbackAndEdit() {
        launch()
        openMenu(of: .scanned)
        app.buttons["Paper info"].tap()
        XCTAssertTrue(app.buttons["Open"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        shot("04b Paper info, details not found")
        dump("04b Paper info tree")
        row("Year").tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        app.typeText("1951")
        shot("04d Edit field, Year")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS '1951'")).firstMatch.waitForExistence(timeout: 10), "Edited year not shown")
        XCTAssertTrue(app.staticTexts["Details source: Edited"].waitForExistence(timeout: 5), "Source badge should read Edited after an edit")
        shot("04 Paper info after edit")
        dump("04 Paper info after edit tree")
        app.buttons["Remove from library"].tap()
        XCTAssertTrue(app.staticTexts["Remove this paper?"].waitForExistence(timeout: 10))
        shot("04c Remove confirmation from 04b")
        app.buttons["Remove"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Library"].waitForExistence(timeout: 10), "Removing from Paper info should return to the Library")
        XCTAssertTrue(card(.scanned).waitForNonExistence(timeout: 10))
    }

    func testPaperInfoDOIRows() {
        launch()
        openMenu(of: .ecology)
        app.buttons["Paper info"].tap()
        XCTAssertTrue(app.buttons["Open"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        let find = app.buttons["Find Information from DOI"]
        let doi = row("DOI")
        XCTAssertTrue(doi.label.contains("10.1002/ece3.7201"), "DOI row should show the DOI found in the PDF: \(doi.label)")
        XCTAssertTrue(find.exists, "Find Information from DOI row missing")
        XCTAssertTrue(find.isEnabled, "Find Information from DOI should be active with a DOI")
        frames("04 DOI rows frames", of: ["doi": doi, "find": find, "added": app.staticTexts["Added"], "authors": row("Authors")])
        XCTAssertEqual(doi.frame.height, 44, accuracy: 1)
        XCTAssertEqual(find.frame.height, 44, accuracy: 1)
        XCTAssertEqual(find.frame.width, doi.frame.width, accuracy: 1)
        XCTAssertEqual(find.frame.minX, doi.frame.minX, accuracy: 1)
        XCTAssertEqual(doi.frame.minY - row("Authors").frame.minY, 132, accuracy: 1)
        XCTAssertEqual(find.frame.minY - doi.frame.minY, 132, accuracy: 1)
        XCTAssertEqual(app.staticTexts["Added"].frame.midY, find.frame.minY - 22, accuracy: 2)
        XCTAssertTrue(app.staticTexts["Details source: From PDF"].exists)
        shot("04 Paper info, DOI and Find Information rows")
        let copy = app.buttons["Copy DOI"]
        XCTAssertTrue(copy.exists, "Copy target missing on the DOI row")
        XCTAssertEqual(copy.frame.width, 44, accuracy: 1)
        XCTAssertEqual(copy.frame.height, 44, accuracy: 1)
        copy.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Copied'")).firstMatch.waitForExistence(timeout: 3), "The copy icon should copy")
        XCTAssertFalse(app.buttons["Save"].exists, "The copy icon must not open the editor")
        Thread.sleep(forTimeInterval: 2)
        row("DOI").tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 10), "A tap on the DOI row should open the editor")
        XCTAssertEqual(app.textFields.firstMatch.value as? String, "10.1002/ece3.7201")
        shot("04d Edit field, DOI")
        app.buttons["Cancel"].tap()
        Thread.sleep(forTimeInterval: 1)
        backButton().tap()
        XCTAssertTrue(app.staticTexts["Library"].waitForExistence(timeout: 10))

        openMenu(of: .scanned)
        app.buttons["Paper info"].tap()
        XCTAssertTrue(app.buttons["Open"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(row("DOI").label.hasSuffix("Add"), "DOI row should read Add without a DOI")
        XCTAssertFalse(find.isEnabled, "Find Information from DOI should be dimmed without a DOI")
        shot("04b Paper info, no DOI")
        row("DOI").tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        app.typeText("10.1234/hand.5")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS '10.1234/hand.5'")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Details source: From file name"].exists, "A DOI entered by hand should keep the source badge")
        XCTAssertFalse(app.staticTexts["Details source: Edited"].exists)
        XCTAssertTrue(find.isEnabled, "Find Information from DOI should be active after a DOI is entered")
        shot("04b Paper info, DOI entered by hand")
    }

    func testImportFromFiles() {
        launch()
        app.buttons["Import"].tap()
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'qa-import-sample'")).firstMatch
        if !file.waitForExistence(timeout: 15) {
            shot("03 File picker, first view")
            let browse = app.buttons.matching(NSPredicate(format: "label == 'Browse'")).firstMatch
            if browse.exists { browse.tap() }
            if !file.waitForExistence(timeout: 5), browse.exists { browse.tap() }
            let local = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'On My iPhone'")).firstMatch
            if !file.waitForExistence(timeout: 5), local.exists { local.tap() }
        }
        shot("03 File picker")
        guard file.waitForExistence(timeout: 15) else {
            dump("03 File picker tree")
            XCTFail("Sample PDF not found in the file picker")
            return
        }
        Thread.sleep(forTimeInterval: 1)
        file.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let open = app.buttons["Open"]
        if open.waitForExistence(timeout: 3) { open.tap() }
        XCTAssertTrue(app.buttons["Add to library"].waitForExistence(timeout: 30), "Import sheet did not appear")
        Thread.sleep(forTimeInterval: 1)
        shot("03 Import")
        dump("03 Import tree")
        frames("03 Import frames", of: [
            "add": app.buttons["Add to library"],
            "cancel": app.buttons["Cancel"],
            "newShelf": app.buttons["New shelf"],
            "title": app.staticTexts["Import paper"]
        ])
        app.buttons["New shelf"].tap()
        Thread.sleep(forTimeInterval: 1)
        shot("03 Import, New shelf")
        if app.alerts.firstMatch.exists {
            app.alerts.textFields.firstMatch.typeText("Design")
            app.alerts.buttons["Add"].tap()
        }
        Thread.sleep(forTimeInterval: 1)
        shot("03 Import, shelf added")
        app.buttons["Add to library"].tap()
        XCTAssertTrue(row("Design, 1 paper").waitForExistence(timeout: 20), "Imported paper not on the new shelf")
        shot("01 Library after import")
        app.buttons["Import"].tap()
        if file.waitForExistence(timeout: 15) {
            Thread.sleep(forTimeInterval: 1)
            file.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            if open.waitForExistence(timeout: 3) { open.tap() }
            let duplicate = app.staticTexts["This paper is already in your library"]
            if !duplicate.waitForExistence(timeout: 10), app.buttons["Add to library"].exists {
                shot("03 Import sheet for a duplicate file")
                app.buttons["Add to library"].tap()
            }
            XCTAssertTrue(duplicate.waitForExistence(timeout: 20), "Duplicate import should show the 03b alert")
            shot("03b Import error, duplicate")
            dump("03b tree")
        }
    }

    func testSettingsAndChoices() {
        launchWithStoredSettings()
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        shot("11 Settings")
        dump("11 Settings tree")
        let rows = ["Appearance", "Reading font", "Text size", "Default view", "Open papers at", "Scanned PDFs", "Shelf for new imports"]
        for (index, name) in rows.enumerated() {
            let button = row(name)
            XCTAssertTrue(button.waitForExistence(timeout: 5), "Settings row \(name) missing")
            note("11 row \(name)", "\(button.label) \(button.frame)")
            button.tap()
            XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5), "Choice screen \(name) did not open")
            let letter = ["a", "b", "c", "d", "e", "f", "g"][index]
            shot("11\(letter) \(name)")
            let options = app.scrollViews.buttons.allElementsBoundByIndex.map { "\($0.label)\($0.isSelected ? " [selected]" : "")" }
            note("11\(letter) options", options.joined(separator: " | "))
            backButton().tap()
        }
        row("Privacy").tap()
        XCTAssertTrue(app.navigationBars["Privacy"].waitForExistence(timeout: 5))
        shot("11h Privacy")
        backButton().tap()
        row("Open papers at").tap()
        app.buttons["Last position"].tap()
        XCTAssertTrue(app.buttons["Last position"].isSelected, "Choice should apply at once")
        shot("11e Open papers at, Last position chosen")
        backButton().tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Last position'")).firstMatch.waitForExistence(timeout: 5), "Settings row should show the new value")
        row("Open papers at").tap()
        app.buttons["Bookmark"].tap()
        backButton().tap()
        row("Appearance").tap()
        app.buttons["Dark"].tap()
        Thread.sleep(forTimeInterval: 1)
        shot("11a Appearance, Dark chosen")
        backButton().tap()
        shot("11 Settings dark")
        row("Appearance").tap()
        app.buttons["System"].tap()
        backButton().tap()
    }
}
