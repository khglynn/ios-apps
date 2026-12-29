import XCTest

/// ynai opened in the Simulator, and one of its made-up purchases sent, held and filed. kit/bin/simulator runs these in order, against the
/// live site, and the last is on a phone that never had the app, with the site out of reach.
///
/// The purchase is looked at on the lock screen, and held as it comes down over the Home Screen. It's the same notification with the same
/// four answers, but Xcode's touch, however long, is only a tap to a lock screen (iOS 26.2 and 26.5, December 29, 2026).
final class Checks: XCTestCase {
    private let app = XCUIApplication(), phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { if testRun?.totalFailureCount ?? 0 > 0 { picture("failed, \(name.filter(\.isLetter))") } }

    func test1_Filed() {
        opened()
        picture("1 opens")
        sendOne(allowing: true)
        XCUIDevice.shared.press(.home)
        hold("Looks like Groceries", for: "File in Groceries")
        picture("3 held")
        for one in ["Dining Out", "Pick another", "Later"] { XCTAssert(phone.buttons[one].exists, "\(one) isn’t there") }
        press("File in Groceries")
        sleep(3)
        XCTAssertNotEqual(app.state, .runningForeground, "filing it opened the app")
        look(at: "Stamped!", as: "4 filed")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssert(words("STAMPED! H-E-B is in Groceries").waitForExistence(timeout: 20), "the page didn’t hear")
        picture("5 and ynai knows")
        XCTAssert(words("Approve 8").waitForExistence(timeout: 8), "it’s still on the list")            // nine, till it slides out
    }

    /// "Stamped!" comes without a sound or a banner, so there'd be nothing to hold. YNAI_LOUD gives it one, in a debug build.
    func test2_TakenBackThenPickAnother() {
        app.launchEnvironment = ["YNAI_LOUD": "1"]
        opened()
        sendOne(allowing: false)
        XCUIDevice.shared.press(.home)
        hold("Looks like Groceries", for: "Dining Out")
        press("Dining Out")
        hold("Stamped!", for: "Whoops, go back")
        picture("6 it can be taken back")
        press("Whoops, go back")
        hold("Looks like Groceries", for: "Pick another")
        press("Pick another")
        XCTAssert(app.wait(for: .runningForeground, timeout: 20), "Pick another didn’t open ynai")
        XCTAssert(app.webViews.textFields.firstMatch.waitForExistence(timeout: 20), "its categories aren’t open")
        sleep(1)
        picture("7 pick another")
    }

    func test2b_OnTheLockScreen() {
        opened()
        sendOne(allowing: false)
        look(at: "Looks like Groceries", as: "8 on the lock screen")
    }

    func test3_NoSignal_NeverOpened() {
        app.launch()
        XCTAssert(app.buttons["Try again"].waitForExistence(timeout: 90))
        picture("9 first open with no signal")
    }

    private func opened() {
        app.launch()
        XCTAssert(words("These good to approve?").waitForExistence(timeout: 120), "the page never came")
        sleep(2)
    }
    private func sendOne(allowing: Bool) {
        let send = app.webViews.buttons.matching(NSPredicate(format: "label CONTAINS 'Ding my lock screen'")).firstMatch
        XCTAssert(send.waitForExistence(timeout: 10), "nothing sends one to the lock screen")
        let allow = phone.alerts.buttons["Allow"], coming = words("Here it comes!")
        for _ in 1...3 where !coming.exists {                     // a slow Mac can miss a tap
            send.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            if allowing, allow.waitForExistence(timeout: 5) { picture("2 asks once"); allow.tap() }
            if coming.waitForExistence(timeout: 4) { return }
        }
        XCTAssert(coming.exists, "it doesn’t say it’s on its way")
    }
    /// Held as it comes down from the top, before it goes away again.
    private func hold(_ some: String, for button: String) {
        notification(some).press(forDuration: 1.2)
        guard phone.buttons[button].waitForExistence(timeout: 8) else { return XCTFail("holding \(some) doesn’t offer \(button)\n\(phone.debugDescription)") }
        sleep(1)
    }
    private func banner(_ some: String) -> XCUIElement {
        phone.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'NotificationShortLookView' AND label CONTAINS %@", some)).firstMatch
    }
    private func notification(_ some: String) -> XCUIElement {
        let one = banner(some)
        XCTAssert(one.waitForExistence(timeout: 30), "\(some) never came\n\(phone.debugDescription)")
        return one
    }
    /// On the lock screen. It can be there and folded away, as "1 Notification" at the foot of it, or under what came before the last unlock
    /// (where a silent one that came with the phone open can go), and then it's drawn up.
    private func look(at some: String, as name: String) {
        for _ in 1...2 { XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton")); sleep(2) }      // off, and on again
        let one = banner(some)
        if one.waitForExistence(timeout: 8) { sleep(2) }
        if !one.exists || !one.isHittable {
            phone.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).press(forDuration: 0.05, thenDragTo: phone.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
            sleep(2)
            _ = notification(some)
        }
        picture(name)
        XCTAssert(one.isHittable, "\(some) can’t be seen\n\(phone.debugDescription)")
    }
    private func press(_ name: String) {
        let one = phone.buttons[name]
        XCTAssert(one.waitForExistence(timeout: 15), "no \(name)\n\(phone.debugDescription)")
        one.tap()
        sleep(1)
    }
    private func words(_ some: String) -> XCUIElement { app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", some)).firstMatch }
    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }
}
