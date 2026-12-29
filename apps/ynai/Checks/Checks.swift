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
        XCUIDevice.shared.press(.home)                             // E: as a banner on the Home Screen
        look("E banner", waiting: true)
        hold(1.2); after("E hold")
        debug("E")

        again(); XCUIDevice.shared.press(.home)
        look("F banner", waiting: true)
        if one.exists, one.isHittable { one.swipeDown() }; after("F swiped down")
        debug("F")

        again(); XCUIDevice.shared.press(.home)                    // G: Notification Center, on an unlocked phone
        look("G banner", waiting: true); sleep(8)
        drag(0.0, 0.8); sleep(2); look("G in Notification Center", waiting: false)
        hold(1.2); after("G hold")
        debug("G")

        again(); lockButton(); sleep(12)                           // D: the lock button once, and the purchase wakes the phone
        look("D by itself", waiting: true)
        hold(0.7); after("D short hold")
        hold(4); after("D long hold")
        if one.exists, one.isHittable { one.swipeLeft() }; after("D swiped left")
        debug("D")

        again(); lockButton(); sleep(2); lockButton()              // H: brought back up from "1 Notification"
        look("H locked", waiting: true); sleep(3)
        drag(0.6, 0.3); sleep(2); look("H drawn up", waiting: false)
        hold(1.2); after("H hold")
        debug("H")
    }
    private func hold(_ seconds: Double) { if one.exists, one.isHittable { one.press(forDuration: seconds) } else { picture("nothing to hold") } }
    private func drag(_ from: Double, _ to: Double) {
        phone.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: from)).press(forDuration: 0.05, thenDragTo: phone.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: to)))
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
        picture("\(name), \(came ? "there at \(Int(one.frame.minY))" : "not there")")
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
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot(), quality: .low)
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }
}
