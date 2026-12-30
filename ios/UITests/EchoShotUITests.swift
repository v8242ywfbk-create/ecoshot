import XCTest

final class EchoShotUITests: XCTestCase {
    @MainActor
    func testCountdownCanBeCancelledAndTakesPhoto() {
        let app = XCUIApplication()
        app.launch()
        screenshot(app, "1-Start")

        app.buttons["timer-10"].tap()
        XCTAssertTrue(app.staticTexts["countdown"].waitForExistence(timeout: 3))
        screenshot(app, "2-Countdown")
        app.buttons["Countdown abbrechen"].tap()
        XCTAssertTrue(app.staticTexts["Countdown abgebrochen"].waitForExistence(timeout: 3))

        app.buttons["timer-3"].tap()
        XCTAssertTrue(app.staticTexts["Foto gesichert"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["countdown"].exists)
        screenshot(app, "3-Gesichert")
    }

    @MainActor
    private func screenshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
