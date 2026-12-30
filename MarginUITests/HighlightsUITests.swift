// UI tests for highlight flows: create in either view, see in the other, note, list.
import XCTest

@MainActor
final class HighlightsUITests: MarginUITestCase {
    private let yellow = "Yellow, circle"
    private let sage = "Sage, triangle"

    private func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        app.windows.firstMatch.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
    }

    private func menuChip(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    private func yellowPixels() -> (count: Int, centre: CGPoint) {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else { return (0, .zero) }
        let width = image.width
        let height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return (0, .zero) }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        var count = 0
        var sumX = 0
        var sumY = 0
        var y = height * 14 / 100
        while y < height * 86 / 100 {
            var x = 0
            while x < width {
                let index = (y * width + x) * 4
                let red = Int(bytes[index])
                let green = Int(bytes[index + 1])
                let blue = Int(bytes[index + 2])
                if red > 170, green > 150, red >= green, red - blue > 70, green - blue > 45 {
                    count += 1
                    sumX += x
                    sumY += y
                }
                x += 2
            }
            y += 2
        }
        guard count > 0 else { return (0, .zero) }
        let scale = CGFloat(width) / max(app.windows.firstMatch.frame.width, 1)
        return (count, CGPoint(x: CGFloat(sumX / count) / scale, y: CGFloat(sumY / count) / scale))
    }

    private func yellowOnScreen() -> Int {
        yellowPixels().count
    }

    @discardableResult
    private func selectInReflowed() -> (paragraph: SeenText, spot: CGPoint)? {
        let paragraphs = visibleParagraphs()
        guard let paragraph = paragraphs.first(where: { $0.frame.minY >= readingArea.minY && $0.frame.minY < readingArea.maxY - 120 }) ?? covering(paragraphs) else {
            XCTFail("No paragraph to select")
            return nil
        }
        let spot = CGPoint(x: paragraph.frame.minX + 90, y: max(paragraph.frame.minY, readingArea.minY) + 44)
        point(spot.x, spot.y).press(forDuration: 1.1)
        XCTAssertTrue(menuChip(yellow).waitForExistence(timeout: 6), "Highlight menu did not appear over the selection")
        return (paragraph, spot)
    }

    private func selectInColumn() {
        let from = point(110, 330)
        let to = point(300, 362)
        from.press(forDuration: 0.7, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(menuChip(yellow).waitForExistence(timeout: 6), "Highlight menu did not appear over the column selection")
    }

    private func openList() {
        app.buttons["Highlights"].tap()
        XCTAssertTrue(app.buttons["More"].waitForExistence(timeout: 10), "Highlights list did not open")
        Thread.sleep(forTimeInterval: 0.8)
    }

    private func rows() -> [String] {
        app.cells.allElementsBoundByIndex.map { cell in
            let label = cell.label
            return label.isEmpty ? cell.buttons.firstMatch.label : label
        }
    }

    private func leaveList() {
        app.buttons["Back"].tap()
        XCTAssertTrue(app.buttons["Reading"].waitForExistence(timeout: 10))
    }

    func testHighlightMadeInReflowedShowsInColumn() {
        launch()
        openReader(.ecology)
        XCTAssertFalse(waitForParagraphs().isEmpty)
        readerSwipeUp(2)
        let before = yellowOnScreen()
        selectInReflowed()
        shot("08 Selection and color, reflowed")
        frames("08 menu frames", of: ["yellow": menuChip(yellow), "sage": menuChip(sage), "note": app.buttons["Note"], "copy": app.buttons["Copy"]])
        menuChip(yellow).tap()
        Thread.sleep(forTimeInterval: 1.5)
        let reflowed = yellowOnScreen()
        shot("05 Reflowed with a highlight")
        note("yellow in reflowed", "before \(before), after \(reflowed)")
        XCTAssertGreaterThan(reflowed, before + 150, "No yellow highlight drawn in reflowed view")
        openList()
        let listed = rows()
        shot("10 Highlights, one row")
        note("10 rows", listed.joined(separator: " | "))
        XCTAssertEqual(listed.count, 1, "The new highlight should be the only row")
        leaveList()
        switchMode(to: "Column")
        XCTAssertTrue(isColumnView(), "Column view not shown")
        openList()
        app.cells.firstMatch.tap()
        XCTAssertTrue(app.buttons["Reading"].waitForExistence(timeout: 10), "Tapping a row should return to the reader")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(isColumnView(), "List jump should keep column view")
        let column = yellowOnScreen()
        shot("08d Column with the highlight made in reflowed")
        note("yellow in column", "\(column)")
        XCTAssertGreaterThan(column, 150, "Highlight made in reflowed is not drawn in column view")
    }

    func testHighlightMadeInColumnShowsInReflowed() {
        launch()
        openReader(.ecology)
        XCTAssertFalse(waitForParagraphs().isEmpty)
        switchMode(to: "Column")
        XCTAssertTrue(isColumnView(), "Column view not shown")
        app.buttons["Next column"].tap()
        Thread.sleep(forTimeInterval: 2)
        let before = yellowOnScreen()
        selectInColumn()
        shot("08d Column view selection")
        menuChip(yellow).tap()
        Thread.sleep(forTimeInterval: 1.5)
        let column = yellowOnScreen()
        shot("08d Column with a highlight")
        note("yellow in column", "before \(before), after \(column)")
        XCTAssertGreaterThan(column, before + 150, "No yellow highlight drawn in column view")
        openList()
        let listed = rows()
        note("10 rows", listed.joined(separator: " | "))
        XCTAssertEqual(listed.count, 1, "The new highlight should be the only row")
        leaveList()
        switchMode(to: "Reflowed")
        XCTAssertFalse(waitForParagraphs().isEmpty)
        openList()
        app.cells.firstMatch.tap()
        XCTAssertTrue(app.buttons["Reading"].waitForExistence(timeout: 10), "Tapping a row should return to the reader")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(isColumnView(timeout: 2), "List jump should keep reflowed view")
        let reflowed = yellowOnScreen()
        shot("05 Reflowed with the highlight made in column")
        note("yellow in reflowed", "\(reflowed)")
        XCTAssertGreaterThan(reflowed, 150, "Highlight made in column is not drawn in reflowed view")
    }

    func testNoteOnHighlight() {
        launch()
        openReader(.ecology)
        XCTAssertFalse(waitForParagraphs().isEmpty)
        readerSwipeUp(2)
        guard let made = selectInReflowed() else { return }
        app.buttons["Note"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 10), "Note sheet did not open")
        Thread.sleep(forTimeInterval: 1)
        shot("08b Add note")
        let noteBox = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Note'")).allElementsBoundByIndex.max { $0.frame.height < $1.frame.height }
        XCTAssertNotNil(noteBox, "Note field missing")
        noteBox?.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap()
        Thread.sleep(forTimeInterval: 1)
        app.typeText("Checked by QA")
        shot("08c Add note, keyboard up")
        menuChip(yellow).tap()
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 10), "Save should close the note sheet")
        Thread.sleep(forTimeInterval: 1)
        shot("05 Reflowed with a noted highlight")
        openList()
        let listed = rows()
        shot("10 Highlights with a note")
        note("10 rows", listed.joined(separator: " | "))
        XCTAssertEqual(listed.count, 1)
        XCTAssertTrue(listed.first?.contains("Checked by QA") ?? false, "The note should show in the highlight row")
        leaveList()
        Thread.sleep(forTimeInterval: 1)
        let mark = yellowPixels()
        note("08b spots", "pressed \(made.spot), highlight now at \(mark.centre), \(mark.count) pixels")
        XCTAssertGreaterThan(mark.count, 150, "The noted highlight is not on screen after Save")
        point(mark.centre.x, mark.centre.y).tap()
        XCTAssertTrue(app.buttons["Remove highlight"].waitForExistence(timeout: 10), "A tap on the highlight should open its sheet")
        shot("08b Highlight sheet, existing note")
        let kept = app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS 'Checked by QA'")).firstMatch.exists
        XCTAssertTrue(kept, "The saved note should be shown in the sheet")
        app.buttons["Remove highlight"].tap()
        XCTAssertTrue(app.buttons["Remove highlight"].waitForNonExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        openList()
        shot("10 Highlights empty")
        XCTAssertEqual(rows().count, 0, "Removing from the sheet should empty the list")
    }

    func testHighlightsListFiltersJumpAndRemove() {
        launch()
        openReader(.ecology)
        XCTAssertFalse(waitForParagraphs().isEmpty)
        readerSwipeUp(2)
        guard let first = selectInReflowed() else { return }
        menuChip(yellow).tap()
        Thread.sleep(forTimeInterval: 1)
        readerSwipeUp(6)
        selectInReflowed()
        menuChip(sage).tap()
        Thread.sleep(forTimeInterval: 1)
        shot("05 Reflowed with a sage highlight")
        openList()
        shot("10 Highlights")
        dump("10 Highlights tree")
        let all = rows()
        note("10 rows", all.joined(separator: " | "))
        XCTAssertEqual(all.count, 2, "Two highlights expected")
        frames("10 frames", of: ["back": app.buttons["Back"], "more": app.buttons["More"], "all": app.buttons["All"], "yellow": menuChip(yellow), "sage": menuChip(sage)])
        menuChip(sage).tap()
        Thread.sleep(forTimeInterval: 0.8)
        shot("10 Highlights, sage filter")
        XCTAssertEqual(rows().count, 1, "Sage filter should show one row")
        app.buttons.matching(NSPredicate(format: "label == 'Rose, square'")).firstMatch.tap()
        Thread.sleep(forTimeInterval: 0.8)
        shot("10 Highlights, no match")
        XCTAssertEqual(rows().count, 0, "Rose filter should show no rows")
        app.buttons["All"].tap()
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertEqual(rows().count, 2, "All should show both rows again")
        app.buttons["More"].tap()
        XCTAssertTrue(app.buttons["Copy all as text"].waitForExistence(timeout: 5), "Copy all missing from the menu")
        shot("10 Highlights, more menu")
        app.buttons["Copy all as text"].tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(app.alerts.firstMatch.exists, "Copy all should not raise an alert")
        app.cells.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["Reading"].waitForExistence(timeout: 10), "Tapping a row should return to the reader")
        Thread.sleep(forTimeInterval: 2)
        let shown = visibleParagraphs()
        shot("05 Reflowed after list jump")
        note("after jump", shown.prefix(3).map { MarginUITestCase.start($0.label, 50) }.joined(separator: " || ") + " ### wanted " + MarginUITestCase.start(first.paragraph.label, 50))
        XCTAssertTrue(shown.contains { $0.label == first.paragraph.label }, "List jump did not show the highlighted paragraph")
        XCTAssertGreaterThan(yellowOnScreen(), 150, "The highlight is not on screen after the jump")
        openList()
        app.cells.element(boundBy: 0).swipeLeft()
        XCTAssertTrue(app.buttons["Remove"].waitForExistence(timeout: 5), "Swipe should offer Remove")
        shot("10 Highlights, swipe remove")
        app.buttons["Remove"].tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(rows().count, 1, "Swipe remove should leave one row")
        leaveList()
        Thread.sleep(forTimeInterval: 2)
        let left = yellowOnScreen()
        shot("05 Reflowed after removing in the list")
        note("yellow after list removal", "\(left)")
        XCTAssertLessThan(left, 150, "A highlight removed in the list is still drawn in the reader")
    }

    func testHighlightScreensDark() {
        launch(appearance: "dark")
        openReader(.ecology)
        XCTAssertFalse(waitForParagraphs().isEmpty)
        readerSwipeUp(2)
        selectInReflowed()
        shot("08 Selection and color, dark")
        app.buttons["Note"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 10), "Note sheet did not open")
        Thread.sleep(forTimeInterval: 1)
        shot("08b Add note, dark")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        shot("05 Reflowed with a highlight, dark")
        openList()
        shot("10 Highlights, dark")
        XCTAssertEqual(rows().count, 1)
        leaveList()
        switchMode(to: "Column")
        XCTAssertTrue(isColumnView(), "Column view not shown")
        openList()
        app.cells.firstMatch.tap()
        XCTAssertTrue(app.buttons["Reading"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        shot("08d Column with a highlight, dark")
        XCTAssertGreaterThan(yellowOnScreen(), 150, "Highlight is not drawn on the page image in Dark mode")
    }
}
