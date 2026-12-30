// Smoke UI test: launch with seeded fixtures, open paper 01, switch to column view, return to the library.
import XCTest

final class ReaderSmokeUITests: XCTestCase {
    @MainActor func testOpenFixtureSwitchToColumnAndReturn() {
        let app = XCUIApplication()
        app.launchArguments = ["-margin-ui-testing"]
        app.launch()

        let title = app.staticTexts["Seed dispersal by carnivores in temperate and tropical dry forests"]
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        title.firstMatch.tap()

        let reading = app.buttons["Reading"]
        XCTAssertTrue(reading.waitForExistence(timeout: 30))
        reading.tap()

        let column = app.buttons["Column"]
        XCTAssertTrue(column.waitForExistence(timeout: 10))
        column.tap()

        let done = app.buttons["Done"]
        if done.waitForExistence(timeout: 5) {
            done.tap()
        }

        let back = app.buttons["Back"]
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        back.tap()

        XCTAssertTrue(app.staticTexts["Library"].waitForExistence(timeout: 10))
    }
}
