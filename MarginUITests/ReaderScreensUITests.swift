// Walks the reader in both views: controls, bookmark, jump back, opening position and mode switching.
import XCTest

final class ReaderScreensUITests: MarginUITestCase {
    private var pill: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Back to'")).firstMatch
    }

    private func top(_ paragraphs: [SeenText]) -> SeenText? {
        paragraphs.first { $0.frame.minY >= readingArea.minY - 4 } ?? paragraphs.first
    }

    private func describe(_ paragraphs: [SeenText]) -> String {
        paragraphs.prefix(4).map { "y=\(Int($0.frame.minY)) \(MarginUITestCase.start($0.label, 50))" }.joined(separator: " || ")
    }

    private func step() {
        let next = app.buttons["Next column"].exists ? app.buttons["Next column"] : app.buttons["Next page"]
        if next.exists { next.tap() }
        Thread.sleep(forTimeInterval: 1.5)
    }

    func testReflowedAndColumnScreens() {
        launch()
        openReader(.ecology)
        let first = waitForParagraphs()
        XCTAssertFalse(first.isEmpty, "No reflowed text for fixture 01")
        shot("05 Reader reflowed, page 1")
        readerSwipeUp(3)
        shot("05 Reader reflowed")
        dump("05 Reader tree")
        frames("05 Reader frames", of: [
            "back": app.buttons["Back"],
            "bookmarkTop": bookmarkButtons.first ?? app.buttons["none"],
            "bookmarkBar": bookmarkButtons.last ?? app.buttons["none"],
            "library": app.buttons["Library"],
            "highlights": app.buttons["Highlights"],
            "figures": app.buttons["Figures"],
            "reading": app.buttons["Reading"]
        ])
        note("05 Bookmark buttons", "count \(bookmarkButtons.count): \(bookmarkButtons.map { "\($0.label) \($0.frame)" })")
        app.buttons["Highlights"].tap()
        app.buttons["Figures"].tap()
        Thread.sleep(forTimeInterval: 0.5)
        shot("05 Reader after tapping Highlights and Figures")
        switchMode(to: "Column")
        let label = columnLabel()
        XCTAssertFalse(label.isEmpty, "Column view exposes no page text")
        shot("06 Reader column")
        dump("06 Reader column tree")
        frames("06 Column frames", of: [
            "nextColumn": app.buttons["Next column"],
            "nextPage": app.buttons["Next page"],
            "back": app.buttons["Back"],
            "reading": app.buttons["Reading"]
        ])
        var steps = 0
        while app.buttons["Next column"].exists, steps < 6 {
            app.buttons["Next column"].tap()
            steps += 1
            Thread.sleep(forTimeInterval: 0.8)
        }
        note("06 column steps to Next page", "\(steps)")
        XCTAssertTrue(app.buttons["Next page"].waitForExistence(timeout: 10), "Last column should offer Next page")
        shot("06 Reader column, last column")
        app.buttons["Next page"].tap()
        Thread.sleep(forTimeInterval: 2)
        shot("06 Reader column, next page")
        closeReader()
        openReader(.math)
        _ = waitForParagraphs()
        switchMode(to: "Column")
        _ = columnLabel()
        XCTAssertTrue(app.buttons["Next page"].waitForExistence(timeout: 20), "Single column page should offer Next page")
        XCTAssertFalse(app.buttons["Next column"].exists)
        shot("06b Reader column, single column page")
        closeReader()
        openReader(.scanned)
        let scanned = waitForParagraphs(timeout: 240)
        XCTAssertFalse(scanned.isEmpty, "No reflowed text for the scanned fixture")
        shot("05 Reader reflowed, scanned")
        switchMode(to: "Column")
        _ = columnLabel(timeout: 240)
        shot("06 Reader column, scanned")
    }

    func testTreeOfFixture01() {
        launch()
        openReader(.ecology)
        Thread.sleep(forTimeInterval: 6)
        let all = seen(.any).filter { $0.label.count > 60 }
        print("QA-NOTE [tree 01 reflowed] " + all.prefix(12).map { "w=\(Int($0.frame.width)) y=\(Int($0.frame.minY)) h=\(Int($0.frame.height)) \($0.label.prefix(30))" }.joined(separator: " || "))
        print("QA-DUMP\n\(app.debugDescription.prefix(6000))\nQA-END")
        switchMode(to: "Column")
        Thread.sleep(forTimeInterval: 6)
        let column = seen(.any).filter { $0.label.count > 60 }
        print("QA-NOTE [tree 01 column] " + column.prefix(12).map { "w=\(Int($0.frame.width)) y=\(Int($0.frame.minY)) h=\(Int($0.frame.height)) \($0.label.prefix(30))" }.joined(separator: " || "))
    }

    func testReaderDark() {
        launch(appearance: "dark")
        openReader(.ecology)
        _ = waitForParagraphs()
        readerSwipeUp(3)
        shot("05 Reader reflowed dark")
        openControls()
        Thread.sleep(forTimeInterval: 0.8)
        shot("07b Reader controls dark")
        app.buttons["Column"].tap()
        closeControls()
        _ = columnLabel()
        shot("06 Reader column dark")
    }

    func testReaderControls() {
        launch(textSize: nil)
        openReader(.physics)
        _ = waitForParagraphs()
        openControls()
        Thread.sleep(forTimeInterval: 0.8)
        shot("07b Reader controls, no bookmark")
        dump("07b Reader controls tree")
        frames("07b Controls frames", of: [
            "title": app.staticTexts["Reading"],
            "done": app.buttons["Done"],
            "reflowed": app.buttons["Reflowed"],
            "column": app.buttons["Column"],
            "smaller": app.buttons["Smaller"],
            "larger": app.buttons["Larger"],
            "place": app.buttons["Place here"],
            "jump": app.buttons["Jump back"]
        ])
        XCTAssertTrue(app.buttons["Place here"].exists, "07b: first button should read Place here")
        XCTAssertFalse(app.buttons["Jump back"].isEnabled, "07b: Jump back should be disabled without a bookmark")
        XCTAssertTrue(app.buttons["Reflowed"].isSelected, "Reflowed segment should be selected")
        for _ in 0..<5 where app.buttons["Larger"].isEnabled {
            app.buttons["Larger"].tap()
        }
        XCTAssertTrue(app.staticTexts["22 pt"].waitForExistence(timeout: 5), "Larger should stop at 22 pt")
        shot("07 Reader controls, 22 pt")
        closeControls()
        shot("05 Reader reflowed at 22 pt")
        openControls()
        for _ in 0..<5 where app.buttons["Smaller"].isEnabled {
            app.buttons["Smaller"].tap()
        }
        XCTAssertTrue(app.staticTexts["16 pt"].waitForExistence(timeout: 5), "Smaller should stop at 16 pt")
        closeControls()
        shot("05 Reader reflowed at 16 pt")
        openControls()
        app.buttons["Larger"].tap()
        XCTAssertTrue(app.staticTexts["18 pt"].waitForExistence(timeout: 5))
        app.buttons["Place here"].tap()
        XCTAssertTrue(app.buttons["Move here"].waitForExistence(timeout: 10), "Place here should set the bookmark")
        Thread.sleep(forTimeInterval: 2)
        shot("07 Reader controls")
        let card = seen(.staticText).filter { $0.label.hasPrefix("Page ") }
        note("07 bookmark card label", card.map(\.label).joined(separator: " | "))
        XCTAssertTrue(app.buttons["Jump back"].isEnabled)
        app.buttons["Column"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        shot("07 Reader controls over column view")
        XCTAssertTrue(app.buttons["Column"].isSelected, "Column segment should be selected after the tap")
        closeControls()
        shot("06 Reader column after switching in the sheet")
        closeReader()
        shot("01 Library after reading")
        openReader(.physics)
        let reopened = columnLabel(timeout: 15)
        shot("06 Reader reopened")
        XCTAssertFalse(reopened.isEmpty, "Paper should reopen in the view last used")
    }

    func testBookmarkAndJumpBackPill() {
        launch()
        openReader(.ecology)
        _ = waitForParagraphs()
        readerSwipeUp(3)
        let marked = visibleParagraphs()
        note("bookmark placed at", describe(marked))
        XCTAssertEqual(bookmarkButtons.count, 2, "Expected the top bookmark button and the toolbar bookmark button")
        bookmarkButtons.first?.tap()
        Thread.sleep(forTimeInterval: 1.5)
        shot("05 Reader with bookmark set")
        XCTAssertFalse(pill.exists, "Jump back pill shown before any detour")
        readerSwipeUp(8)
        let away = visibleParagraphs()
        note("scrolled away to", describe(away))
        shot("05 Reader scrolled away from the bookmark")
        note("pill after scrolling away", pill.exists ? pill.label : "no pill")
        bookmarkButtons.last?.tap()
        Thread.sleep(forTimeInterval: 2)
        let atBookmark = visibleParagraphs()
        note("after toolbar Bookmark", describe(atBookmark))
        shot("05 Reader after jump to bookmark")
        if let wanted = top(marked) {
            XCTAssertTrue(atBookmark.contains { $0.label == wanted.label }, "Jump to bookmark did not show the bookmarked paragraph")
        }
        XCTAssertTrue(pill.waitForExistence(timeout: 5), "Jump back pill missing after the jump to the bookmark")
        note("pill label", pill.exists ? "\(pill.label) \(pill.frame)" : "no pill")
        if pill.exists {
            pill.tap()
            Thread.sleep(forTimeInterval: 2)
            let returned = visibleParagraphs()
            note("after pill", describe(returned))
            shot("05 Reader after Jump back pill")
            if let wanted = top(away) {
                XCTAssertTrue(returned.contains { $0.label == wanted.label }, "Pill did not return to the place left")
            }
            XCTAssertTrue(pill.waitForNonExistence(timeout: 5), "Pill should go once the return stack is empty")
        }
        readerSwipeUp(4)
        openControls()
        Thread.sleep(forTimeInterval: 1)
        shot("07 Reader controls with bookmark")
        app.buttons["Jump back"].tap()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(app.buttons["Done"].exists, "Jump back should close the sheet")
        let again = visibleParagraphs()
        if let wanted = top(marked) {
            XCTAssertTrue(again.contains { $0.label == wanted.label }, "Sheet Jump back did not show the bookmarked paragraph")
        }
        shot("05 Reader after sheet Jump back")
        note("pill after sheet Jump back", pill.exists ? pill.label : "no pill")
        switchMode(to: "Column")
        _ = columnLabel()
        Thread.sleep(forTimeInterval: 1)
        shot("06 Reader column with Jump back pill")
        frames("06 pill frames", of: ["pill": pill, "back": app.buttons["Back"], "bookmarkTop": bookmarkButtons.first ?? app.buttons["none"]])
    }

    private func openingPosition(openAt: String) -> (marked: [SeenText], left: [SeenText], reopened: [SeenText]) {
        launch(openAt: openAt)
        openReader(.ecology)
        _ = waitForParagraphs()
        readerSwipeUp(3)
        let marked = visibleParagraphs()
        bookmarkButtons.first?.tap()
        Thread.sleep(forTimeInterval: 1.5)
        readerSwipeUp(9)
        let left = visibleParagraphs()
        shot("Open at \(openAt): place left")
        closeReader()
        openReader(.ecology)
        let reopened = waitForParagraphs()
        Thread.sleep(forTimeInterval: 2)
        let settled = visibleParagraphs()
        shot("Open at \(openAt): reopened")
        note("Open at \(openAt)", "marked: \(describe(marked)) ### left: \(describe(left)) ### reopened: \(describe(settled))")
        return (marked, left, settled.isEmpty ? reopened : settled)
    }

    func testOpensAtBookmark() {
        let seen = openingPosition(openAt: "bookmark")
        if let wanted = top(seen.marked) {
            XCTAssertTrue(seen.reopened.contains { $0.label == wanted.label }, "Open papers at Bookmark did not reopen at the bookmark")
        }
    }

    func testOpensAtLastPosition() {
        let seen = openingPosition(openAt: "lastPosition")
        if let wanted = top(seen.left) {
            XCTAssertTrue(seen.reopened.contains { $0.label == wanted.label }, "Open papers at Last position did not reopen where the reader was left")
        }
    }

    func testOpensAtLastPositionWithoutBookmark() {
        launch(openAt: "bookmark")
        openReader(.social)
        _ = waitForParagraphs()
        readerSwipeUp(7)
        let left = visibleParagraphs()
        closeReader()
        openReader(.social)
        _ = waitForParagraphs()
        Thread.sleep(forTimeInterval: 2)
        let reopened = visibleParagraphs()
        shot("Open at bookmark, no bookmark: reopened")
        note("Open at bookmark, no bookmark", "left: \(describe(left)) ### reopened: \(describe(reopened))")
        if let wanted = top(left) {
            XCTAssertTrue(reopened.contains { $0.label == wanted.label }, "A paper without a bookmark should reopen at the last position")
        }
    }

    func testLastPositionInColumnView() {
        launch(defaultView: "column", openAt: "lastPosition")
        openReader(.ecology)
        _ = waitForParagraphs(timeout: 8)
        shot("Default view Column: first open")
        XCTAssertFalse(columnLabel(timeout: 8).isEmpty, "Default view Column should open a new paper in column view")
        _ = ensureColumn()
        for _ in 0..<3 { step() }
        let left = columnLabel()
        shot("Column last position: place left")
        closeReader()
        openReader(.ecology)
        Thread.sleep(forTimeInterval: 3)
        let reopened = columnLabel()
        shot("Column last position: reopened")
        note("Column last position", "left: \(MarginUITestCase.start(left, 80)) ### reopened: \(MarginUITestCase.start(reopened, 80))")
        XCTAssertEqual(MarginUITestCase.start(reopened, 120), MarginUITestCase.start(left, 120), "Column view did not reopen on the column that was left")
    }

    private func switchKeepsPosition(_ fixture: Fixture, swipes: Int, wait: TimeInterval = 120) {
        launch()
        openReader(fixture)
        XCTAssertFalse(waitForParagraphs(timeout: wait).isEmpty, "No reflowed text for fixture \(fixture.rawValue)")
        for round in 1...2 {
            readerSwipeUp(swipes)
            Thread.sleep(forTimeInterval: 1)
            let before = visibleParagraphs()
            let first = before.first
            guard let wanted = top(before) else {
                shot("\(fixture.rawValue) round \(round): no paragraph on screen")
                XCTFail("No paragraph on screen for fixture \(fixture.rawValue) round \(round)")
                continue
            }
            shot("\(fixture.rawValue) round \(round): reflowed before")
            switchMode(to: "Column")
            let region = columnLabel(timeout: wait)
            Thread.sleep(forTimeInterval: 1)
            shot("\(fixture.rawValue) round \(round): column")
            let holdsFirst = first.map { MarginUITestCase.shares($0.label, with: region) } ?? false
            let inColumn = MarginUITestCase.shares(wanted.label, with: region) || holdsFirst
            XCTAssertTrue(inColumn, "Fixture \(fixture.rawValue) round \(round): column holds neither paragraph from the top of the screen")
            switchMode(to: "Reflowed")
            _ = waitForParagraphs(timeout: wait)
            Thread.sleep(forTimeInterval: 1.5)
            let after = visibleParagraphs()
            shot("\(fixture.rawValue) round \(round): reflowed after")
            let back = after.first { $0.label == wanted.label } ?? after.first { $0.label == first?.label }
            XCTAssertNotNil(back, "Fixture \(fixture.rawValue) round \(round): neither top paragraph on screen after switching back")
            note("\(fixture.rawValue) round \(round)", "first y=\(first.map { String(Int($0.frame.minY)) } ?? "-") \(MarginUITestCase.start(first?.label ?? "", 40)) holds: \(holdsFirst) ### wanted y=\(Int(wanted.frame.minY)) \(MarginUITestCase.start(wanted.label, 60)) ### column holds it: \(inColumn) ### column starts: \(MarginUITestCase.start(region, 60)) ### after y=\(back.map { String(Int($0.frame.minY)) } ?? "absent") ### after: \(describe(after))")
        }
        switchMode(to: "Column")
        _ = columnLabel(timeout: wait)
        step()
        step()
        let stepped = columnLabel(timeout: wait)
        shot("\(fixture.rawValue) stepped: column")
        switchMode(to: "Reflowed")
        _ = waitForParagraphs(timeout: wait)
        Thread.sleep(forTimeInterval: 1.5)
        let landed = visibleParagraphs()
        shot("\(fixture.rawValue) stepped: reflowed")
        let held = landed.prefix(3).contains { MarginUITestCase.shares($0.label, with: stepped) }
        note("\(fixture.rawValue) stepped", "column starts: \(MarginUITestCase.start(stepped, 80)) ### reflowed: \(describe(landed)) ### match: \(held)")
        XCTAssertTrue(held, "Fixture \(fixture.rawValue): reflowed view does not show the column that was on screen")
    }

    func testSwitchKeepsPositionFixture01() {
        switchKeepsPosition(.ecology, swipes: 4)
    }

    func testSwitchKeepsPositionFixture02() {
        switchKeepsPosition(.physics, swipes: 4)
    }

    func testSwitchKeepsPositionFixture03() {
        switchKeepsPosition(.social, swipes: 4)
    }

    func testSwitchKeepsPositionFixture04() {
        switchKeepsPosition(.math, swipes: 4)
    }

    func testSwitchKeepsPositionFixture05() {
        switchKeepsPosition(.scanned, swipes: 2, wait: 240)
    }

    func testSwitchFromLowerInAColumn() {
        launch()
        openReader(.ecology)
        _ = waitForParagraphs()
        let region = ensureColumn()
        let window = app.windows.firstMatch
        for _ in 0..<3 {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.38)), withVelocity: .slow, thenHoldForDuration: 0.4)
        }
        Thread.sleep(forTimeInterval: 1)
        let afterScroll = columnLabel()
        shot("Column scrolled down inside one column")
        switchMode(to: "Reflowed")
        _ = waitForParagraphs()
        Thread.sleep(forTimeInterval: 1.5)
        let landed = visibleParagraphs()
        shot("Reflowed after switching from lower in the column")
        let words = MarginUITestCase.squeeze(afterScroll)
        let place = top(landed).flatMap { paragraph -> Int? in
            let piece = MarginUITestCase.squeeze(paragraph.label.split(separator: " ").prefix(5).joined())
            guard let range = words.range(of: piece) else { return nil }
            return words.distance(from: words.startIndex, to: range.lowerBound) * 100 / max(words.count, 1)
        }
        note("Switch from lower in the column", "same column still shown: \(MarginUITestCase.start(region, 40) == MarginUITestCase.start(afterScroll, 40)) ### reflowed top paragraph starts at \(place.map { "\($0)%" } ?? "not found") of the column text ### \(describe(landed))")
    }

    func testSymbolsOnFixture03AndFixture04() {
        launch()
        openReader(.math)
        _ = waitForParagraphs()
        shot("Symbols: fixture 04 page 0, top")
        var texts: [String] = []
        for index in 0..<6 {
            texts += seen(.staticText).filter { $0.frame.intersects(readingArea) }.map(\.label)
            readerSwipeUp(2)
            shot("Symbols: fixture 04 page 0, part \(index + 1)")
        }
        var unique: [String] = []
        for text in texts where !unique.contains(text) { unique.append(text) }
        let math = unique.joined(separator: "\n")
        note("Symbols fixture 04 page 0", math)
        XCTAssertTrue(math.contains("Z_G(h)"), "Fixture 04 page 0 should read Z_G(h)")
        XCTAssertTrue(math.contains("Sᴰ⁻¹"), "Fixture 04 page 0 should read Sᴰ⁻¹")
        XCTAssertTrue(math.contains("aₖzᵏ"), "Fixture 04 page 0 should read aₖzᵏ")
        closeReader()
        openReader(.social)
        _ = waitForParagraphs()
        var region = ensureColumn()
        var steps = 0
        while !region.contains("age²"), steps < 22 {
            step()
            region = columnLabel(timeout: 10)
            steps += 1
        }
        note("Symbols fixture 03 column", "\(steps) steps, found age²: \(region.contains("age²")) ### \(region)")
        shot("Symbols: fixture 03 page 5, column")
        XCTAssertTrue(region.contains("age²"), "Fixture 03 page 5 should read age²")
        switchMode(to: "Reflowed")
        _ = waitForParagraphs()
        Thread.sleep(forTimeInterval: 1.5)
        var social: [String] = []
        for index in 0..<4 {
            social += seen(.staticText).filter { $0.frame.intersects(readingArea) }.map(\.label)
            shot("Symbols: fixture 03 page 5, reflowed \(index + 1)")
            readerSwipeUp(2)
        }
        var seenOnce: [String] = []
        for text in social where !seenOnce.contains(text) { seenOnce.append(text) }
        note("Symbols fixture 03 page 5", seenOnce.joined(separator: "\n"))
    }
}
