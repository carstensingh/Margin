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

    func testPreviousPillStepsBack() {
        launch()
        openReader(.ecology)
        _ = waitForParagraphs()
        let first = ensureColumn()
        let previousColumn = app.buttons["Previous column"]
        let previousPage = app.buttons["Previous page"]
        let nextColumn = app.buttons["Next column"]
        XCTAssertTrue(nextColumn.waitForExistence(timeout: 20), "The first page of fixture 01 should offer Next column")
        XCTAssertFalse(previousColumn.exists || previousPage.exists, "No previous pill on the first column of the first page")
        shot("06 First column, no previous pill")
        nextColumn.tap()
        XCTAssertTrue(previousColumn.waitForExistence(timeout: 10), "A later column should offer Previous column")
        Thread.sleep(forTimeInterval: 1.5)
        let forward = app.buttons["Next column"].exists ? app.buttons["Next column"] : app.buttons["Next page"]
        frames("06 Pill frames", of: ["previous": previousColumn, "step": forward, "window": app.windows.firstMatch])
        shot("06 Reader column with both pills")
        XCTAssertEqual(previousColumn.frame.minX, 24, accuracy: 1.5, "The previous pill sits 24 pt from the left edge")
        XCTAssertEqual(previousColumn.frame.height, 44, accuracy: 1)
        XCTAssertEqual(previousColumn.frame.midY, forward.frame.midY, accuracy: 1, "Both pills share a baseline")
        XCTAssertEqual(app.windows.firstMatch.frame.maxX - forward.frame.maxX, 24, accuracy: 1.5)
        let second = columnLabel()
        XCTAssertNotEqual(MarginUITestCase.start(second, 60), MarginUITestCase.start(first, 60))
        previousColumn.tap()
        XCTAssertTrue(previousColumn.waitForNonExistence(timeout: 10), "Previous column should return to the first column")
        XCTAssertEqual(MarginUITestCase.start(columnLabel(), 60), MarginUITestCase.start(first, 60))
        var steps = 0
        while app.buttons["Next column"].exists, steps < 6 {
            app.buttons["Next column"].tap()
            steps += 1
            Thread.sleep(forTimeInterval: 0.8)
        }
        let last = columnLabel()
        XCTAssertTrue(app.buttons["Next page"].waitForExistence(timeout: 10))
        app.buttons["Next page"].tap()
        XCTAssertTrue(previousPage.waitForExistence(timeout: 20), "The first column of page 2 should offer Previous page")
        Thread.sleep(forTimeInterval: 1.5)
        shot("06 First column of page 2, Previous page")
        previousPage.tap()
        XCTAssertTrue(previousColumn.waitForExistence(timeout: 20), "Previous page should land on the last column of the page before")
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(MarginUITestCase.start(columnLabel(), 60), MarginUITestCase.start(last, 60))
        var pulls = 0
        let window = app.windows.firstMatch
        while previousColumn.exists, pulls < 8 {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75)), withVelocity: .default, thenHoldForDuration: 0)
            pulls += 1
            Thread.sleep(forTimeInterval: 1.5)
        }
        note("06 pulls down to reach the first column", "\(pulls)")
        shot("06 After swiping down to the first column")
        XCTAssertFalse(previousColumn.exists, "Swiping down should step back to the first column")
        XCTAssertEqual(MarginUITestCase.start(columnLabel(), 60), MarginUITestCase.start(first, 60))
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
        app.buttons["Figures"].tap()
        Thread.sleep(forTimeInterval: 0.8)
        shot("05 Reader after tapping Figures")
        let close = app.buttons.matching(NSPredicate(format: "label IN {'Close', 'Dismiss', 'Done'}")).firstMatch
        if close.exists {
            close.tap()
        } else if !app.buttons["Reading"].isHittable {
            app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.231)).tap()
        }
        Thread.sleep(forTimeInterval: 0.8)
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

    func testNoteMarkerUnderANotedHighlight() {
        launch()
        openReader(.ecology)
        let paragraphs = waitForParagraphs()
        guard let paragraph = paragraphs.first(where: { $0.frame.minY > 150 && $0.frame.minY < 500 }) ?? covering(paragraphs) else {
            XCTFail("No paragraph to select")
            return
        }
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: paragraph.frame.minX + 90, dy: max(paragraph.frame.minY, 150) + 44)).press(forDuration: 1.1)
        XCTAssertTrue(app.buttons["Note"].waitForExistence(timeout: 6), "Highlight menu did not appear")
        shot("08 Selection with handles")
        app.buttons["Note"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 10), "Note sheet did not open")
        let box = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Note'")).allElementsBoundByIndex.max { $0.frame.height < $1.frame.height }
        box?.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap()
        Thread.sleep(forTimeInterval: 1)
        app.typeText("Compare with the 2019 survey.")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 10))
        let marker = app.buttons["highlight-note"]
        var swipes = 0
        while !(marker.exists && marker.frame.midY > 150 && marker.frame.midY < 720), swipes < 6 {
            readerSwipeUp()
            swipes += 1
        }
        XCTAssertTrue(marker.exists, "The note marker is missing under the noted highlight")
        XCTAssertEqual(marker.label, "Compare with the 2019 survey.")
        shot("05 Note marker under a noted highlight")
        marker.tap()
        XCTAssertTrue(app.buttons["Remove highlight"].waitForExistence(timeout: 10), "A tap on the note marker should open the highlight sheet")
        app.buttons["Remove highlight"].tap()
        XCTAssertTrue(marker.waitForNonExistence(timeout: 10), "The marker should go with its highlight")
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
        let reopened = isColumnView(timeout: 15)
        shot("06 Reader reopened")
        XCTAssertTrue(reopened, "Paper should reopen in the view last used")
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
        if let wanted = covering(left) {
            XCTAssertTrue(reopened.contains { $0.label == wanted.label }, "A paper without a bookmark should reopen at the last position")
        }
    }

    func testLastPositionInColumnView() {
        launch(defaultView: "column", openAt: "lastPosition")
        openReader(.ecology)
        let opened = isColumnView(timeout: 20)
        shot("Default view Column: first open")
        XCTAssertTrue(opened, "Default view Column should open a new paper in column view")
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
        XCTAssertFalse(left.isEmpty, "No column text to compare")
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
            XCTAssertTrue(isColumnView(timeout: wait), "Fixture \(fixture.rawValue) round \(round): column view not shown")
            let region = columnLabel(timeout: fixture == .scanned ? 10 : wait)
            Thread.sleep(forTimeInterval: 1)
            shot("\(fixture.rawValue) round \(round): column")
            let holdsFirst = first.map { MarginUITestCase.shares($0.label, with: region, reach: 4000) } ?? false
            let inColumn = MarginUITestCase.shares(wanted.label, with: region, reach: 4000) || holdsFirst
            if fixture == .scanned, region.isEmpty {
                note("\(fixture.rawValue) round \(round) column", "scanned page exposes no text, column check left to the return trip")
            } else {
                XCTAssertTrue(inColumn, "Fixture \(fixture.rawValue) round \(round): column holds neither paragraph from the top of the screen")
            }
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
        XCTAssertTrue(isColumnView(timeout: wait), "Fixture \(fixture.rawValue): column view not shown")
        step()
        step()
        let stepped = columnLabel(timeout: fixture == .scanned ? 10 : wait)
        shot("\(fixture.rawValue) stepped: column")
        switchMode(to: "Reflowed")
        _ = waitForParagraphs(timeout: wait)
        Thread.sleep(forTimeInterval: 1.5)
        let landed = visibleParagraphs()
        shot("\(fixture.rawValue) stepped: reflowed")
        let held = landed.prefix(3).contains { MarginUITestCase.shares($0.label, with: stepped, reach: 4000) }
        note("\(fixture.rawValue) stepped", "column starts: \(MarginUITestCase.start(stepped, 80)) ### reflowed: \(describe(landed)) ### match: \(held)")
        if fixture == .scanned, stepped.isEmpty {
            XCTAssertFalse(landed.isEmpty, "Fixture \(fixture.rawValue): no reflowed text after stepping in column view")
        } else {
            XCTAssertTrue(held, "Fixture \(fixture.rawValue): reflowed view does not show the column that was on screen")
        }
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
        _ = ensureColumn()
        var region = columnLabel()
        for _ in 0..<8 where !region.hasPrefix("1 | INTRODUCTION") {
            step()
            region = columnLabel()
        }
        XCTAssertTrue(region.hasPrefix("1 | INTRODUCTION"), "The Introduction column was not reached")
        let window = app.windows.firstMatch
        for _ in 0..<2 {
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
        XCTAssertEqual(MarginUITestCase.start(region, 40), MarginUITestCase.start(afterScroll, 40), "Scrolling inside the column should not change the column")
        XCTAssertGreaterThanOrEqual(place ?? -1, 12, "Reflowed should land where the column was scrolled to, not at its top")
    }

    private func cachedBlocks(page: Int, since: Date) -> [(text: [Character], scripts: [(kind: String, start: Int)])] {
        let files = FileManager.default
        let containers = URL(fileURLWithPath: NSHomeDirectory()).deletingLastPathComponent()
        var blocks: [(text: [Character], scripts: [(kind: String, start: Int)])] = []
        for container in (try? files.contentsOfDirectory(at: containers, includingPropertiesForKeys: nil)) ?? [] {
            let roots = ["Library/Caches/TextCache", "tmp/MarginUITest/TextCache"].map { container.appendingPathComponent($0) }
            let found = roots.flatMap { files.enumerator(at: $0, includingPropertiesForKeys: [.contentModificationDateKey])?.allObjects as? [URL] ?? [] }
            for file in found where file.lastPathComponent == "\(page).json" && file.deletingLastPathComponent().lastPathComponent.hasPrefix("v") {
                let changed = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                guard changed >= since,
                      let data = try? Data(contentsOf: file),
                      let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let list = root["blocks"] as? [[String: Any]] else { continue }
                for block in list {
                    let runs = (block["scripts"] as? [[String: Any]] ?? []).compactMap { run -> (kind: String, start: Int)? in
                        guard let kind = run["kind"] as? String, let range = run["range"] as? [Int], let start = range.first else { return nil }
                        return (kind, start)
                    }
                    blocks.append((Array(block["text"] as? String ?? ""), runs))
                }
            }
        }
        return blocks
    }

    private func hasScript(_ kind: String, on offset: Int, of phrase: String, page: Int, since: Date) -> Bool {
        let wanted = Array(phrase)
        return cachedBlocks(page: page, since: since).contains { block in
            guard block.text.count >= wanted.count else { return false }
            return (0...(block.text.count - wanted.count)).contains { index in
                Array(block.text[index..<(index + wanted.count)]) == wanted && block.scripts.contains { $0.kind == kind && $0.start == index + offset }
            }
        }
    }

    func testSymbolsOnFixture03AndFixture04() {
        let began = Date().addingTimeInterval(-2)
        launch()
        openReader(.math)
        XCTAssertFalse(waitForParagraphs().isEmpty, "No reflowed text for fixture 04")
        shot("Symbols: fixture 04 page 0, top")
        for index in 0..<3 {
            readerSwipeUp(2)
            shot("Symbols: fixture 04 page 0, part \(index + 1)")
        }
        XCTAssertFalse(cachedBlocks(page: 0, since: began).isEmpty, "No text cached for fixture 04 page 0 in this run")
        XCTAssertTrue(hasScript("subscript", on: 1, of: "ZG(h)", page: 0, since: began), "Fixture 04 page 0: G in ZG(h) should be a subscript run")
        XCTAssertTrue(hasScript("subscript", on: 1, of: "akzk", page: 0, since: began), "Fixture 04 page 0: first k in akzk should be a subscript run")
        XCTAssertTrue(hasScript("superscript", on: 3, of: "akzk", page: 0, since: began), "Fixture 04 page 0: last k in akzk should be a superscript run")
        closeReader()
        openReader(.social)
        _ = waitForParagraphs()
        _ = ensureColumn()
        var steps = 0
        while !hasScript("superscript", on: 3, of: "age2", page: 5, since: began), steps < 24 {
            step()
            steps += 1
        }
        note("Symbols fixture 03", "\(steps) column steps before page 5 was cached with age2 raised")
        shot("Symbols: fixture 03 page 5, column")
        XCTAssertTrue(hasScript("superscript", on: 3, of: "age2", page: 5, since: began), "Fixture 03 page 5: 2 in age2 should be a superscript run")
        XCTAssertTrue(hasScript("subscript", on: 6, of: "factori", page: 5, since: began), "Fixture 03 page 5: i in factori should be a subscript run")
    }
}
