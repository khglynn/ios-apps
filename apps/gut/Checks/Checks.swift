import XCTest

/// Gut Diary opened and used, in the Simulator, with the plain page that stands in for its own (stand-in/). So this is about what
/// the app does round a page: it opens with no signal on a phone that never had it, what's said is still there the next time, a
/// copy can leave by the share sheet, and what's deleted stays deleted.
final class Checks: XCTestCase {
    private let app = XCUIApplication()
    override func setUp() { continueAfterFailure = false }

    func test1_NoSignal_NeverOpenedBefore() {
        app.launch()
        XCTAssert(words("Nothing kept yet").waitForExistence(timeout: 60), "the page never came")
        XCTAssert(words("Not in this phone’s backup").waitForExistence(timeout: 10), "the diary would go into the phone's backup")
        picture("1 opens")
        let box = app.webViews.textViews.firstMatch
        tap(box)
        box.typeText("okay today")
        tap(button("Keep it"))
        XCTAssert(words("Kept: okay today").waitForExistence(timeout: 10), "it wasn't kept")
    }

    func test2_StillThere() {
        app.launch()
        XCTAssert(words("Kept: okay today").waitForExistence(timeout: 60), "what was kept is gone")
        tap(button("Keep a copy"))
        let sheet = app.otherElements["ActivityListView"]
        XCTAssert(sheet.waitForExistence(timeout: 20), "the share sheet never came")
        sleep(2)
        picture("2 a copy")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap()
        XCTAssert(words("No copy made").waitForExistence(timeout: 15), "the page wasn't told the sheet was closed")
    }

    func test3_DeletedStaysDeleted() {
        app.launch()
        XCTAssert(words("Kept: okay today").waitForExistence(timeout: 60), "what was kept is gone")
        // Put away once, so the app has made its spare copy.
        XCUIDevice.shared.press(.home)
        sleep(3)
        app.activate()
        tap(button("Delete it all"))
        XCTAssert(words("Nothing kept yet").waitForExistence(timeout: 10), "it wasn't deleted")
        app.terminate()
        app.launch()
        XCTAssert(words("Nothing kept yet").waitForExistence(timeout: 60), "what was deleted came back")
        picture("3 deleted")
    }

    private func words(_ some: String) -> XCUIElement { app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", some)).firstMatch }
    private func button(_ name: String) -> XCUIElement { app.webViews.buttons[name].firstMatch }
    private func tap(_ one: XCUIElement) {
        XCTAssert(one.waitForExistence(timeout: 20), "nothing to tap")
        one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }
    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }
}
