// Base case for Margin UI tests: seeded launch, screenshot attachments and shared reader helpers.
import XCTest

struct SeenText {
    let label: String
    let frame: CGRect
}

@MainActor
class MarginUITestCase: XCTestCase {
    let app = XCUIApplication()

    enum Fixture: String, CaseIterable {
        case ecology = "01"
        case physics = "02"
        case social = "03"
        case math = "04"
        case scanned = "05"

        var titleStart: String {
            switch self {
            case .ecology: "Seed dispersal by carnivores"
            case .physics: "Science Journals"
            case .social: "Heterogeneities in the latent"
            case .math: "Lee–Yang Circle"
            case .scanned: "05-scanned-medicine"
            }
        }
    }

    override func setUp() async throws {
        continueAfterFailure = true
    }

    func launch(appearance: String = "light", defaultView: String = "reflowed", openAt: String = "bookmark", textSize: String? = "points18") {
        app.launchArguments = [
            "-margin-ui-testing",
            "-settings.appearance", appearance,
            "-settings.defaultView", defaultView,
            "-settings.openPapersAt", openAt,
            "-settings.readingFont", "charter",
            "-settings.importShelf", "ask"
        ] + (textSize.map { ["-settings.textSize", $0] } ?? [])
        app.launch()
        waitForLibrary()
    }

    func launchWithStoredSettings() {
        app.launchArguments = ["-margin-ui-testing"]
        app.launch()
        waitForLibrary()
    }

    private func waitForLibrary() {
        XCTAssertTrue(app.staticTexts["Library"].waitForExistence(timeout: 30))
        XCTAssertTrue(card(.scanned).waitForExistence(timeout: 90), "Seeded fixtures did not appear")
        Thread.sleep(forTimeInterval: 1)
    }

    func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func note(_ name: String, _ text: String) {
        let attachment = XCTAttachment(string: text)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        print("QA-NOTE [\(name)] \(text)")
    }

    func dump(_ name: String) {
        let attachment = XCTAttachment(string: app.debugDescription)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func frames(_ name: String, of elements: [String: XCUIElement]) {
        let lines = elements.sorted { $0.key < $1.key }.map { key, element in
            element.exists ? "\(key): \(element.frame)" : "\(key): MISSING"
        }
        note(name, lines.joined(separator: " | "))
    }

    func card(_ fixture: Fixture) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", fixture.titleStart)).firstMatch
    }

    func bringOnScreen(_ target: XCUIElement) {
        let window = app.windows.firstMatch.frame
        for _ in 0..<8 {
            if target.exists {
                let frame = target.frame
                if frame.midX > 30, frame.midX < window.width - 30, frame.midY < window.height - 80 { return }
                if frame.midY >= window.height - 80 {
                    app.swipeUp(velocity: .slow)
                    continue
                }
            }
            let shown = Fixture.allCases.map { card($0) }.first { $0.exists && $0.frame.minX >= 0 && $0.frame.maxX <= window.width }
            guard let shown else { return }
            if target.exists, target.frame.midX <= 30 {
                shown.swipeRight(velocity: .slow)
            } else {
                shown.swipeLeft(velocity: .slow)
            }
            Thread.sleep(forTimeInterval: 0.6)
        }
    }

    func openReader(_ fixture: Fixture) {
        let target = card(fixture)
        bringOnScreen(target)
        XCTAssertTrue(target.waitForExistence(timeout: 30), "No card for fixture \(fixture.rawValue)")
        target.tap()
        XCTAssertTrue(app.buttons["Reading"].waitForExistence(timeout: 30), "Reader did not open for fixture \(fixture.rawValue)")
    }

    func openMenu(of fixture: Fixture) {
        let target = card(fixture)
        bringOnScreen(target)
        XCTAssertTrue(target.waitForExistence(timeout: 30))
        target.press(forDuration: 1.3)
        XCTAssertTrue(app.buttons["Paper info"].waitForExistence(timeout: 10), "Long press menu did not open")
    }

    func closeReader() {
        app.buttons["Back"].tap()
        XCTAssertTrue(app.staticTexts["Library"].waitForExistence(timeout: 10))
    }

    func openControls() {
        app.buttons["Reading"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
    }

    func closeControls() {
        if app.buttons["Done"].exists {
            app.buttons["Done"].tap()
        }
        _ = app.buttons["Done"].waitForNonExistence(timeout: 5)
        Thread.sleep(forTimeInterval: 0.6)
    }

    func ensureColumn(timeout: TimeInterval = 40) -> String {
        if !isColumnView(timeout: 6) {
            switchMode(to: "Column")
        }
        return columnLabel(timeout: timeout)
    }

    func switchMode(to title: String) {
        openControls()
        app.buttons[title].tap()
        closeControls()
    }

    var bookmarkButtons: [XCUIElement] {
        app.buttons.matching(NSPredicate(format: "label IN {'Place bookmark', 'Move bookmark here', 'Go to bookmark'}")).allElementsBoundByIndex.sorted { $0.frame.minY < $1.frame.minY }
    }

    func readerSwipeUp(_ times: Int = 1) {
        let window = app.windows.firstMatch
        for _ in 0..<times {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)), withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        Thread.sleep(forTimeInterval: 0.8)
    }

    var readingArea: CGRect {
        let window = app.windows.firstMatch.frame
        return CGRect(x: 0, y: 118, width: window.width, height: window.height - 118 - 110)
    }

    private func collect(_ node: any XCUIElementSnapshot, type: XCUIElement.ElementType, into found: inout [SeenText]) {
        if node.elementType == type || type == .any, !node.label.isEmpty {
            found.append(SeenText(label: node.label, frame: node.frame))
        }
        for child in node.children {
            collect(child, type: type, into: &found)
        }
    }

    func seen(_ type: XCUIElement.ElementType) -> [SeenText] {
        var found: [SeenText] = []
        let root: any XCUIElementSnapshot
        do {
            root = try app.snapshot()
        } catch {
            print("QA-NOTE [snapshot error] \(String(describing: error).prefix(300))")
            return found
        }
        collect(root, type: type, into: &found)
        return found
    }

    func visibleParagraphs(minimumWords: Int = 12) -> [SeenText] {
        let area = readingArea
        var kept: [SeenText] = []
        for text in seen(.any) where text.frame.intersects(area) && text.frame.width < area.width && text.label.split(separator: " ").count >= minimumWords {
            if !kept.contains(where: { $0.label == text.label }) { kept.append(text) }
        }
        return kept.sorted { $0.frame.minY < $1.frame.minY }
    }

    func waitForParagraphs(timeout: TimeInterval = 40) -> [SeenText] {
        let end = Date().addingTimeInterval(timeout)
        var found = visibleParagraphs()
        while found.isEmpty, Date() < end {
            Thread.sleep(forTimeInterval: 1)
            found = visibleParagraphs()
        }
        return found
    }

    func columnLabel(timeout: TimeInterval = 40) -> String {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            let area = readingArea
            let candidates = seen(.any).filter { $0.frame.width >= area.width - 1 && $0.frame.height < 5000 && $0.frame.intersects(area) && $0.label.count > 20 }
            if let label = candidates.map(\.label).max(by: { $0.count < $1.count }) {
                return label
            }
            Thread.sleep(forTimeInterval: 1)
        }
        return ""
    }

    func isColumnView(timeout: TimeInterval = 15) -> Bool {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Next ' OR label BEGINSWITH 'Previous '")).firstMatch.waitForExistence(timeout: timeout)
    }

    func covering(_ paragraphs: [SeenText]) -> SeenText? {
        paragraphs.last { $0.frame.minY <= readingArea.minY + 30 } ?? paragraphs.first
    }

    static func squeeze(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    static func shares(_ paragraph: String, with region: String, window: Int = 4, reach: Int = 60) -> Bool {
        let words = paragraph.split(separator: " ").prefix(reach).map(String.init)
        let target = squeeze(region)
        guard words.count >= window else { return target.contains(squeeze(paragraph)) }
        return (0...(words.count - window)).contains { start in
            let piece = squeeze(words[start..<(start + window)].joined())
            return piece.count >= 12 && target.contains(piece)
        }
    }

    static func start(_ text: String, _ count: Int = 70) -> String {
        String(text.prefix(count))
    }
}
