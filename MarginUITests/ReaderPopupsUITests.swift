// Screens and flows of the figure, table and equation popups and the Outline button.
import XCTest

final class ReaderPopupsUITests: MarginUITestCase {
    private var pill: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Back to'")).firstMatch
    }

    private func top(_ paragraphs: [SeenText]) -> SeenText? {
        paragraphs.first { $0.frame.minY >= readingArea.minY - 4 } ?? paragraphs.first
    }

    private func crop(_ kind: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "\(kind)-crop").firstMatch
    }

    private func bringCropOnScreen(_ kind: String, swipes: Int = 40) -> XCUIElement {
        let target = crop(kind)
        var left = swipes
        while left > 0, !(target.exists && target.isHittable && readingArea.insetBy(dx: 0, dy: 60).contains(CGPoint(x: target.frame.midX, y: target.frame.midY))) {
            readerSwipeUp(1)
            left -= 1
        }
        return target
    }

    private func popupScreens(appearance: String) {
        launch(appearance: appearance)
        openReader(.ecology)
        _ = waitForParagraphs()
        let figures = app.buttons["Figures"]
        let end = Date().addingTimeInterval(90)
        while !figures.isEnabled, Date() < end { Thread.sleep(forTimeInterval: 1) }
        XCTAssertTrue(figures.isEnabled, "Figures should be enabled for fixture 01")
        let left = top(visibleParagraphs())
        XCTAssertNotNil(left, "No paragraph on screen before the Figures list opens")
        figures.tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Figure 1, page '")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30), "Figures list has no Figure 1 row")
        let rows = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Figure ' OR label BEGINSWITH 'Table '")).allElementsBoundByIndex.map(\.label)
        note("14 Figures rows \(appearance)", rows.joined(separator: " | "))
        shot("14 Figures list \(appearance)")
        XCTAssertTrue(rows.contains { $0.hasPrefix("Table 1, page ") }, "Figures list should hold the tables too")
        row.tap()
        let go = app.buttons["Go to figure"]
        XCTAssertTrue(go.waitForExistence(timeout: 30), "Figure popup did not open from the Figures list")
        let image = app.descendants(matching: .any).matching(identifier: "reference-image").firstMatch
        XCTAssertTrue(image.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        shot("09 Figure popup \(appearance)")
        frames("09 popup frames \(appearance)", of: ["image": image, "go": go, "close": app.buttons["Close"]])
        let caption = app.descendants(matching: .any).matching(identifier: "reference-caption").firstMatch
        XCTAssertTrue(caption.exists, "The figure popup shows no caption")
        XCTAssertEqual(go.frame.minY - caption.frame.maxY, 12, accuracy: 1.5, "Go to should sit 12 pt under the caption")
        note("09 popup title \(appearance)", "\(image.label) ### zoom \(image.value as? String ?? "")")
        XCTAssertTrue(image.label.hasPrefix("Figure 1 · page "), "Unexpected popup title \(image.label)")
        image.pinch(withScale: 2.2, velocity: 1.5)
        Thread.sleep(forTimeInterval: 1)
        let zoomed = image.value as? String ?? ""
        shot("09 Figure popup zoomed \(appearance)")
        XCTAssertNotEqual(zoomed, "1.0×", "Pinch did not zoom the figure")
        image.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.6)).press(forDuration: 0.05, thenDragTo: image.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3)))
        shot("09 Figure popup panned \(appearance)")
        go.tap()
        XCTAssertTrue(go.waitForNonExistence(timeout: 5))
        XCTAssertTrue(pill.waitForExistence(timeout: 10), "Go to figure should arm the Jump back pill")
        XCTAssertFalse(isColumnView(timeout: 2), "Go to figure must stay in reflowed view")
        Thread.sleep(forTimeInterval: 2)
        shot("09 After Go to figure \(appearance)")
        let landed = crop("figure")
        frames("09 figure after Go to \(appearance)", of: ["figure": landed])
        XCTAssertTrue(landed.exists && landed.frame.intersects(readingArea), "The figure block is not on screen after Go to figure")
        XCTAssertLessThan(landed.frame.minY, readingArea.midY, "The figure block should sit at the top of the reading area")
        pill.tap()
        XCTAssertTrue(pill.waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2)
        let returned = top(visibleParagraphs())
        XCTAssertEqual(returned.map { MarginUITestCase.start($0.label, 40) }, left.map { MarginUITestCase.start($0.label, 40) }, "Jump back did not return to the place left")
        XCTAssertEqual(returned?.frame.minY ?? 0, left?.frame.minY ?? -100, accuracy: 3, "Jump back did not return to the exact spot")
        let figure = bringCropOnScreen("figure")
        XCTAssertTrue(figure.exists, "No figure crop found in fixture 01")
        figure.tap()
        XCTAssertTrue(image.waitForExistence(timeout: 20), "Tapping a figure crop did not open the popup")
        Thread.sleep(forTimeInterval: 1)
        shot("09 Figure popup from a crop \(appearance)")
        XCTAssertFalse(go.exists, "A popup opened from the image has no Go to button")
        app.buttons["Close"].tap()
        XCTAssertTrue(image.waitForNonExistence(timeout: 5))
        XCTAssertFalse(pill.exists, "Closing the popup should not arm the pill")
        let table = bringCropOnScreen("table")
        XCTAssertTrue(table.exists, "No table crop found in fixture 01")
        table.tap()
        XCTAssertTrue(image.waitForExistence(timeout: 20), "Tapping a table crop did not open the popup")
        Thread.sleep(forTimeInterval: 2)
        shot("09b Table popup \(appearance)")
        XCTAssertFalse(app.buttons["Go to table"].exists, "A popup opened from the image has no Go to button")
        app.buttons["Close"].tap()
    }

    func testGoToInColumnViewStaysInColumnView() {
        launch()
        openReader(.ecology)
        _ = waitForParagraphs()
        let figures = app.buttons["Figures"]
        let end = Date().addingTimeInterval(90)
        while !figures.isEnabled, Date() < end { Thread.sleep(forTimeInterval: 1) }
        _ = ensureColumn()
        XCTAssertTrue(isColumnView(timeout: 20), "Column view did not open")
        figures.tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Table 1, page '")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30), "Figures list has no Table 1 row")
        row.tap()
        let go = app.buttons["Go to table"]
        XCTAssertTrue(go.waitForExistence(timeout: 30), "A list row should open a popup with Go to table")
        go.tap()
        XCTAssertTrue(pill.waitForExistence(timeout: 10), "Go to table should arm the Jump back pill in column view")
        XCTAssertTrue(isColumnView(timeout: 5), "Go to table must stay in column view")
        Thread.sleep(forTimeInterval: 2)
        shot("09b After Go to table in column view")
        note("Pill after Go to table in column view", pill.label)
        XCTAssertEqual(pill.label, "Back to page 1")
        pill.tap()
        XCTAssertTrue(pill.waitForNonExistence(timeout: 5))
        XCTAssertTrue(isColumnView(timeout: 5))
        shot("09b After Jump back in column view")
    }

    func testFigureAndTablePopups() {
        popupScreens(appearance: "light")
    }

    func testFigureAndTablePopupsDark() {
        popupScreens(appearance: "dark")
    }

    func testFiguresListRowsOpenTheirPopups() {
        launch()
        openReader(.ecology)
        _ = waitForParagraphs()
        let figures = app.buttons["Figures"]
        let end = Date().addingTimeInterval(90)
        while !figures.isEnabled, Date() < end { Thread.sleep(forTimeInterval: 1) }
        figures.tap()
        let first = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Figure 1, page '")).firstMatch
        let second = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Figure 2, page '")).firstMatch
        let table = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Table 1, page '")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 30), "Figures list has no Figure 1 row")
        XCTAssertTrue(app.staticTexts["Figures"].exists, "The sheet should be titled Figures")
        Thread.sleep(forTimeInterval: 3)
        frames("14 Figures row frames", of: ["figure 1": first, "figure 2": second, "table 1": table, "done": app.buttons["Done"]])
        shot("14 Figures list with thumbnails")
        let drawn = app.buttons["Done"].frame.height / 44
        XCTAssertEqual(first.frame.height, 60 * drawn, accuracy: 1, "Rows are 60 pt high in frame 14")
        XCTAssertEqual(second.frame.minY - first.frame.minY, 60 * drawn, accuracy: 1, "Rows follow each other without gaps")
        XCTAssertEqual(first.frame.width, 344, accuracy: 3, "Rows span the sheet inside 20 pt margins")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Go to page'")).firstMatch.exists)
        table.tap()
        XCTAssertTrue(app.buttons["Go to table"].waitForExistence(timeout: 30), "A table row should open the table popup")
        XCTAssertFalse(first.exists, "The list should close when a row opens its popup")
        shot("09b Table popup from the Figures list")
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(figures.waitForExistence(timeout: 10))
        figures.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 20), "The list should open again")
        app.buttons["Done"].tap()
        XCTAssertTrue(first.waitForNonExistence(timeout: 10), "Done should close the list")
    }

    func testFiguresButtonIsDisabledWithoutFigures() {
        launch()
        openReader(.math)
        XCTAssertFalse(waitForParagraphs(timeout: 120).isEmpty, "No reflowed text for fixture 04")
        Thread.sleep(forTimeInterval: 20)
        note("Figures enabled on fixture 04", "\(app.buttons["Figures"].isEnabled)")
        XCTAssertFalse(app.buttons["Figures"].isEnabled, "Figures should be disabled when the paper has none")
    }

    func testCaptionlessFigurePopup() {
        launch()
        openReader(.scanned)
        XCTAssertFalse(waitForParagraphs(timeout: 180).isEmpty, "No reflowed text for fixture 05")
        let figure = bringCropOnScreen("figure", swipes: 60)
        XCTAssertTrue(figure.exists, "The histogram of fixture 05 is not a figure crop")
        figure.tap()
        let image = app.descendants(matching: .any).matching(identifier: "reference-image").firstMatch
        XCTAssertTrue(image.waitForExistence(timeout: 20), "A figure without a caption should still open")
        XCTAssertFalse(app.buttons["Go to figure"].exists, "A popup opened from the image has no Go to button")
        Thread.sleep(forTimeInterval: 2)
        shot("09 Captionless figure popup")
    }

    private func equationScreens(appearance: String) {
        launch(appearance: appearance)
        openReader(.math)
        XCTAssertFalse(waitForParagraphs(timeout: 120).isEmpty, "No reflowed text for fixture 04")
        let equation = bringCropOnScreen("equation")
        XCTAssertTrue(equation.exists, "No equation crop found in fixture 04")
        equation.tap()
        let image = app.descendants(matching: .any).matching(identifier: "reference-image").firstMatch
        XCTAssertTrue(image.waitForExistence(timeout: 20), "Tapping an equation crop did not open the popup")
        Thread.sleep(forTimeInterval: 2)
        shot("09c Equation popup \(appearance)")
        frames("09c popup frames \(appearance)", of: ["image": image, "close": app.buttons["Close"]])
        XCTAssertTrue(image.label.hasPrefix("Equation"), "Unexpected equation title \(image.label)")
        XCTAssertTrue(image.label.contains(" · page "), "Unexpected equation title \(image.label)")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Go to '")).allElementsBoundByIndex.filter { $0.label != "Go to bookmark" }.count, 0, "Equation popup has no Go to button")
        app.buttons["Close"].tap()
        XCTAssertTrue(image.waitForNonExistence(timeout: 5))
        XCTAssertFalse(pill.exists)
    }

    func testEquationPopup() {
        equationScreens(appearance: "light")
    }

    func testEquationPopupDark() {
        equationScreens(appearance: "dark")
    }

    func testOutlineButtonJumpsAndReturns() {
        launch()
        openReader(.ecology)
        let before = waitForParagraphs()
        let outline = app.buttons["Outline"]
        XCTAssertTrue(outline.waitForExistence(timeout: 10), "No Outline button in the Reader Toolbar")
        frames("Toolbar frames", of: ["library": app.buttons["Library"], "outline": outline, "bookmark": app.buttons["Go to bookmark"], "highlights": app.buttons["Highlights"], "figures": app.buttons["Figures"], "reading": app.buttons["Reading"]])
        XCTAssertGreaterThan(outline.frame.minX, app.buttons["Library"].frame.minX)
        XCTAssertLessThan(outline.frame.minX, app.buttons["Highlights"].frame.minX)
        let end = Date().addingTimeInterval(60)
        while !outline.isEnabled, Date() < end { Thread.sleep(forTimeInterval: 1) }
        XCTAssertTrue(outline.isEnabled, "Outline should be enabled for fixture 01")
        outline.tap()
        let entry = app.buttons.matching(NSPredicate(format: "label CONTAINS 'MATERIALS'")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 30), "Outline has no Materials and Methods entry")
        shot("Outline sheet from the Reader Toolbar")
        note("Outline entry", entry.label)
        XCTAssertTrue(entry.label.hasPrefix("2 | MATERIALS AND METHODS"), "Heading text is broken: \(entry.label)")
        entry.tap()
        XCTAssertTrue(pill.waitForExistence(timeout: 10), "Selecting an Outline entry should arm the Jump back pill")
        Thread.sleep(forTimeInterval: 2)
        let landed = seen(.any).filter { $0.label.contains("MATERIALS AND METHODS") && $0.frame.intersects(readingArea) }
        shot("After the Outline jump")
        XCTAssertFalse(landed.isEmpty, "The heading is not on screen after the jump")
        pill.tap()
        Thread.sleep(forTimeInterval: 2)
        let returned = visibleParagraphs()
        XCTAssertEqual(top(returned).map { MarginUITestCase.start($0.label, 40) }, top(before).map { MarginUITestCase.start($0.label, 40) }, "Jump back did not return to the place left")
    }
}
