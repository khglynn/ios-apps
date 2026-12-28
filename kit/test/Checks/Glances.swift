import XCTest

/// An app's widgets, and its card on the lock screen and in the Dynamic Island, where people meet them. For an app's own checks.
extension XCTestCase {
    private var phone: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }

    /// Puts the app's widget on the Home Screen, `size` along in the gallery's own order (small, then wide), and takes both pictures.
    func addWidget(of name: String, size: Int, as picture: String) {
        XCUIDevice.shared.press(.home)
        sleep(2)
        XCUIDevice.shared.press(.home)                            // and to its first page
        sleep(2)
        if !phone.buttons["Edit"].exists { phone.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).press(forDuration: 2.5) }
        let edit = phone.buttons["Edit"]
        if edit.waitForExistence(timeout: 10) { edit.tap(); sleep(1) }
        tapFirst(of: phone.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")), or: "the Home Screen has no Add Widget")
        sleep(3)
        let find = phone.searchFields.firstMatch
        XCTAssert(find.waitForExistence(timeout: 20), "the gallery has nothing to search in\n\(phone.debugDescription)")
        find.tap()
        find.typeText(name)
        sleep(3)
        tapFirst(of: phone.collectionViews.cells.matching(NSPredicate(format: "label CONTAINS %@", name)), or: "the gallery has no \(name)")
        sleep(4)
        for _ in 0..<size { phone.swipeLeft(); sleep(2) }
        take(picture + ", in the gallery")
        tapFirst(of: phone.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")), or: "it can't be added")
        sleep(3)
        let done = phone.buttons["Done"]
        if done.waitForExistence(timeout: 5) { done.tap() } else { XCUIDevice.shared.press(.home) }
        sleep(4)
        take(picture)
    }

    /// The card in the Dynamic Island over the Home Screen, as it is and held open.
    func island(as picture: String) {
        XCUIDevice.shared.press(.home)
        sleep(3)
        take(picture)
        phone.coordinate(withNormalizedOffset: CGVector(dx: 0.33, dy: 0.035)).press(forDuration: 1.6)
        sleep(2)
        take(picture + ", held open")
        XCUIDevice.shared.press(.home)
        sleep(1)
    }
    /// Off, and on again to look at it.
    func lock() { for _ in 1...2 { XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton")); sleep(2) } }

    func take(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }
    private func tapFirst(of these: XCUIElementQuery, or trouble: String) {
        let one = these.firstMatch
        XCTAssert(one.waitForExistence(timeout: 20), "\(trouble)\n\(phone.debugDescription)")
        one.tap()
    }
}
