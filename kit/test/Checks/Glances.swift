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

    /// The card in the Dynamic Island over the Home Screen, as it is and held open. `lowest` is some of its lowest line, which has to be whole:
    /// iOS blacks out the last 13 points of an island held open, whatever is there. Where iOS doesn't say how tall it is, only the picture tells.
    func island(as picture: String, lowest: String? = nil) {
        XCUIDevice.shared.press(.home)
        sleep(3)
        take(picture)
        phone.coordinate(withNormalizedOffset: CGVector(dx: 0.33, dy: 0.035)).press(forDuration: 1.6)
        sleep(2)
        take(picture + ", held open")
        if let lowest {
            let line = phone.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", lowest)).firstMatch
            let open = phone.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'jindo-container-view'")).firstMatch
            let foot = line.exists ? line.frame.maxY : nil, end = open.exists && open.frame.height > 100 ? open.frame.maxY : nil
            print("the island held open ends at \(end.map { "\($0)" } ?? "?") and its lowest line at \(foot.map { "\($0)" } ?? "?")")
            if let foot, let end { XCTAssert(foot <= end - 13, "the island cuts off “\(lowest)”") }
        }
        XCUIDevice.shared.press(.home)
        sleep(1)
    }
    /// Puts the app's widget under the clock on the lock screen, for its picture. Nothing fails here: the way there is iOS's own, by touch,
    /// it moves from one iOS to the next, and a check that leans on it would break for nothing.
    func lookOnTheLockScreen(for name: String, as picture: String) {
        let places = [phone, XCUIApplication(bundleIdentifier: "com.apple.PosterBoard")]
        func tap(_ words: String...) -> Bool {
            for place in places {
                let one = place.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", words)).firstMatch
                if one.waitForExistence(timeout: 6) { one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(2); return true }
            }
            print("no \(words) on the way to the lock screen's widgets")
            return false
        }
        func touch(_ x: Double, _ y: Double, for seconds: Double = 0.1) { phone.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).press(forDuration: seconds); sleep(2) }
        lock()
        touch(0.5, 0.45, for: 2)
        take(picture + ", held")
        guard tap("Customize") else { return }
        _ = tap("Lock Screen", "Customize Lock Screen")
        if !tap("Add Widgets", "Add widgets", "Widgets") { touch(0.5, 0.28) }
        take(picture + ", adding")
        guard tap(name) else { return }
        take(picture + ", its widgets")
        touch(0.5, 0.72)
        _ = tap("Close", "close")
        _ = tap("Done")
        lock()
        take(picture)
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
