import XCTest

/// Which touch opens a notification for XCTest? A run to find out, and nothing else.
final class Checks: XCTestCase {
    private let app = XCUIApplication(), phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    override func setUp() { continueAfterFailure = true }

    func test1_MadeUp_Try() {
        app.launch()
        XCTAssert(words("These good to approve?").waitForExistence(timeout: 120), "the page never came")
        sleep(2)
        send(); let allow = phone.alerts.buttons["Allow"]; if allow.waitForExistence(timeout: 8) { allow.tap() }
        lockButton(); sleep(2); lockButton()                       // A: off and on, as now, then the plain hold on the element itself
        look("A came", waiting: true)
        for (n, seconds) in [1.0, 1.5].enumerated() { one.press(forDuration: seconds); after("A hold \(n + 1)") }
        let middle = one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(forDuration: 1.2, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: -12))); after("B hold, then a little up")
        middle.press(forDuration: 1.2, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: 40))); after("B hold, then down")
        one.swipeLeft(velocity: .slow); after("C swiped left")
        debug("C")

        again()                                                    // D: the lock button once, and the purchase wakes the phone
        lockButton(); sleep(10)
        look("D came by itself", waiting: true)
        one.press(forDuration: 1.2); after("D hold")
        phone.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).press(forDuration: 0.05, thenDragTo: phone.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
        after("D swiped up"); if one.exists { one.press(forDuration: 1.2); after("D hold again") }

        again()                                                    // E: as a banner on the Home Screen
        XCUIDevice.shared.press(.home)
        look("E banner", waiting: true)
        one.press(forDuration: 1.2); after("E hold")
        debug("E")
        XCUIDevice.shared.press(.home); sleep(1)
        again()
        XCUIDevice.shared.press(.home)
        look("F banner", waiting: true)
        one.swipeDown(); after("F swiped down")
        debug("F")

        XCUIDevice.shared.press(.home); sleep(1)                   // G: Notification Center
        phone.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.0)).press(forDuration: 0.05, thenDragTo: phone.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.8)))
        sleep(2); look("G in Notification Center", waiting: false)
        if one.exists { one.press(forDuration: 1.2); after("G hold") }
        debug("G")
    }

    private var one: XCUIElement { phone.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'NotificationShortLookView' AND label CONTAINS 'H-E-B'")).firstMatch }
    private func send() { app.webViews.buttons.matching(NSPredicate(format: "label CONTAINS 'Ding my lock screen'")).firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
    private func again() {
        phone.buttons["Clear"].firstMatch.exists ? phone.buttons["Clear"].firstMatch.tap() : ()
        app.launch()
        XCTAssert(words("These good to approve?").waitForExistence(timeout: 60), "the page never came back")
        sleep(1); send(); _ = words("Here it comes!").waitForExistence(timeout: 5)
    }
    private func lockButton() { XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton")) }
    private func look(_ name: String, waiting: Bool) {
        let came = waiting ? one.waitForExistence(timeout: 25) : one.exists
        picture("\(name), \(came ? "there at \(one.frame)" : "not there")")
    }
    private func after(_ name: String) {
        let offered = phone.buttons["File in Groceries"].exists
        picture("\(name), \(offered ? "OFFERED" : "nothing")")
        sleep(2)
        picture("\(name), 2 s on, \(phone.buttons["File in Groceries"].exists ? "OFFERED" : "nothing")\(one.exists ? " at \(Int(one.frame.minY))" : ", gone")")
    }
    private func debug(_ name: String) {
        let said = XCTAttachment(string: phone.debugDescription)
        said.name = "\(name) what is there"; said.lifetime = .keepAlways
        add(said)
    }
    private func words(_ some: String) -> XCUIElement { app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", some)).firstMatch }
    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }
}
