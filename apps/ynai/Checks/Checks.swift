import XCTest

/// ynai opened in the Simulator, and one of its made-up purchases sent to the lock screen and filed there. kit/bin/simulator runs these in
/// order: those named MadeUp use the page as it's about to be (made-up/site.py), and the last is on a phone that never had the app, with the
/// site out of reach.
final class Checks: XCTestCase {
    private let app = XCUIApplication(), phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { if testRun?.totalFailureCount ?? 0 > 0 { picture("failed, \(name.filter(\.isLetter))") } }

    func test1_MadeUp_FiledOnTheLockScreen() {
        opened()
        picture("1 opens")
        sendOne(allowing: true)
        lock()
        let purchase = onTheLockScreen("H-E-B")
        picture("3 a purchase on the lock screen")
        purchase.press(forDuration: 1.5)
        let file = phone.buttons["File in Groceries"]
        XCTAssert(file.waitForExistence(timeout: 15), "holding it doesn’t say where it can go\n\(phone.debugDescription)")
        sleep(1)
        picture("4 held")
        for one in ["Dining Out", "Pick another", "Later"] { XCTAssert(phone.buttons[one].exists, "\(one) isn’t there") }
        file.tap()
        _ = onTheLockScreen("Stamped!")
        sleep(1)
        XCTAssertNotEqual(app.state, .runningForeground, "filing it opened the app")
        picture("5 filed")
        app.activate()
        XCTAssert(words("STAMPED! H-E-B is in Groceries").waitForExistence(timeout: 20), "the page didn’t hear")
        picture("6 and ynai knows")
        if theNewPage { XCTAssert(words("8 of 8 selected").exists, "it’s still on the list") }
    }

    func test2_MadeUp_TakenBackThenPickAnother() {
        opened()
        sendOne(allowing: false)
        lock()
        onTheLockScreen("H-E-B").press(forDuration: 1.5)
        press("Dining Out")
        onTheLockScreen("Stamped!").press(forDuration: 1.5)
        sleep(1)
        picture("7 it can be taken back")
        press("Whoops, go back")
        onTheLockScreen("H-E-B").press(forDuration: 1.5)
        press("Pick another")
        XCTAssert(app.wait(for: .runningForeground, timeout: 20), "Pick another didn’t open ynai")
        XCTAssert((theNewPage ? app.webViews.textFields.firstMatch : words("H-E-B, pick another")).waitForExistence(timeout: 20), "its categories aren’t open")
        sleep(1)
        picture("8 pick another")
    }

    func test3_NoSignal_NeverOpened() {
        app.launch()
        XCTAssert(app.buttons["Try again"].waitForExistence(timeout: 90))
        picture("9 first open with no signal")
    }

    /// The page with its own half of this (khglynn/ynai#172). The stand-in only says it heard.
    private var theNewPage: Bool { words("Bug or idea?").exists }

    private func opened() {
        app.launch()
        XCTAssert(words("These good to approve?").waitForExistence(timeout: 120), "the page never came")
        sleep(2)
    }
    private func sendOne(allowing: Bool) {
        let send = app.webViews.buttons.matching(NSPredicate(format: "label CONTAINS 'Ding my lock screen'")).firstMatch
        XCTAssert(send.waitForExistence(timeout: 10), "nothing sends one to the lock screen")
        send.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let allow = phone.alerts.buttons["Allow"]
        if allowing, allow.waitForExistence(timeout: 10) { picture("2 asks once"); allow.tap() }
        XCTAssert(words("Here it comes!").waitForExistence(timeout: 10), "it doesn’t say it’s on its way")
    }
    private func onTheLockScreen(_ some: String) -> XCUIElement {
        let one = phone.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'NotificationShortLookView' AND label CONTAINS %@", some)).firstMatch
        XCTAssert(one.waitForExistence(timeout: 30), "\(some) never came\n\(phone.debugDescription)")
        return one
    }
    private func press(_ name: String) {
        let one = phone.buttons[name]
        XCTAssert(one.waitForExistence(timeout: 15), "no \(name)\n\(phone.debugDescription)")
        one.tap()
        sleep(1)
    }
    /// Off, and on again to look at it.
    private func lock() { for _ in 1...2 { XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton")); sleep(2) } }
    private func words(_ some: String) -> XCUIElement { app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", some)).firstMatch }
    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }
}
