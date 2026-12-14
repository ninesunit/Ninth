import XCTest

/// Captures every main screen with demo data so the UI can be reviewed without a device.
/// Run by CI (scheme NinthScreenshots); PNGs go to $SCREENSHOT_DIR.
final class ScreenshotTests: XCTestCase {
    var app: XCUIApplication!
    var dir: URL!

    override func setUp() {
        continueAfterFailure = true
        dir = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] ?? NSTemporaryDirectory())
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        app = XCUIApplication()
        app.launchArguments = ["-demo"]
        app.launch()
        addUIInterruptionMonitor(withDescription: "alerts") { alert in
            for label in ["Allow", "Allow Full Access", "OK", "Don’t Allow", "Not Now"] where alert.buttons[label].exists {
                alert.buttons[label].tap(); return true
            }
            return false
        }
    }

    private func shot(_ name: String) {
        sleep(2)
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(to: dir.appendingPathComponent("\(name).png"))
        let a = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func tab(_ label: String) {
        let b = app.tabBars.buttons[label]
        if b.waitForExistence(timeout: 10) { b.tap() }
    }

    private func open(_ label: String) {
        let b = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
        if b.waitForExistence(timeout: 5) { b.tap() }
    }

    private func back() {
        let b = app.navigationBars.buttons.element(boundBy: 0)
        if b.exists { b.tap() }
    }

    func testCaptureMainScreens() {
        // Dismiss the capability sheet if it shows.
        if app.buttons["Done"].waitForExistence(timeout: 8) { app.buttons["Done"].tap() }
        tab("Ninth"); shot("01-home")
        app.swipeUp(); shot("02-home-scrolled")
        open("Tell Ninth"); shot("03-capture"); 
        if app.buttons["Close"].exists { app.buttons["Close"].tap() }
        tab("Brain"); shot("04-brain")
        open("Ask Ninth"); shot("05-ask"); back()
        tab("Uni"); shot("06-uni")
        app.swipeUp(); shot("07-uni-scrolled")
        tab("Body"); shot("08-body")
        tab("More"); shot("09-more")
        open("Eat"); shot("10-eat"); back()
        open("Money"); shot("11-money"); back()
        open("Games"); shot("12-games"); back()
        open("Recaps"); shot("13-recaps"); back()
        open("Rules"); shot("14-rules"); back()
    }
}
