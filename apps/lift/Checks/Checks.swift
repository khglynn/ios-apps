import XCTest

/// Lift opened and trained in, in the Simulator, against the live site. kit/bin/simulator runs these in order: the site can't be
/// reached for the ones named NoSignal, and the last of them is on a phone that never had the app.
final class Checks: XCTestCase {
    private let app = XCUIApplication(), phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    override func setUp() { continueAfterFailure = false }

    func test1_ASetAndItsRest() {
        app.launch()
        let lift = app.webViews.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lift '")).firstMatch
        XCTAssert(lift.waitForExistence(timeout: 90), "Lift's front page never came")
        picture("1 opens")
        tap(lift)
        let done = app.webViews.buttons["Set done"]
        XCTAssert(done.waitForExistence(timeout: 30))
        sleep(3)
        tap(done)
        let allow = phone.alerts.buttons["Allow"]
        XCTAssert(allow.waitForExistence(timeout: 20), "it didn't ask to ring: is the site telling the app about rest?")
        allow.tap()
        sleep(2)
        picture("2 resting")

        XCUIDevice.shared.press(.home)
        sleep(3)
        picture("3 another app")
        lock(); lock()                                            // off, and on again to look at it
        XCTAssert(words("Set 2 of").waitForExistence(timeout: 20), "no card on the lock screen")
        picture("4 locked")
        XCTAssert(words("Rest is over").waitForExistence(timeout: 200), "nothing said the rest was over")
        sleep(4)
        picture("5 rest is over")
    }

    func test2_NoSignal_InTheMiddleOfAWorkout() {
        app.launch()
        XCTAssert(app.webViews.buttons["Set done"].waitForExistence(timeout: 60), "it didn't open again with no signal")
        sleep(3)
        picture("6 no signal")
    }

    func test3_NoSignal_NeverOpenedBefore() {
        app.launch()
        XCTAssert(app.buttons["Try again"].waitForExistence(timeout: 90))
        picture("7 first open with no signal")
    }

    /// Where it is on the screen: a page's own button can have something of the page's lying over it.
    private func tap(_ one: XCUIElement) { one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
    private func words(_ some: String) -> XCUIElement { phone.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", some)).firstMatch }
    private func lock() { XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton")); sleep(2) }
    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }
}
