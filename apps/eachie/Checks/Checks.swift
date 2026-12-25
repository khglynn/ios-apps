import XCTest

/// Never merged: is it the app that doesn't go back on a swipe from the edge, or the way a check swipes?
final class Checks: XCTestCase {
    private let app = XCUIApplication()

    func test1_FirstOpenEver() { time("fresh install, cold Simulator") }
    func test2_LaterOpens() { for n in 1...4 { time("later open \(n)"); app.terminate() } }
    func test3_NeverOpenedBefore() { time("fresh install, warm Simulator") }
    private func time(_ what: String) {
        app.launch()
        _ = app.staticTexts["watching"].waitForExistence(timeout: 60)
        for _ in 0..<40 { if app.staticTexts["watching"].label.contains("ON THE SCREEN") { break }; sleep(1) }
        sleep(1)
        print("RESULT \(what): \(app.staticTexts["watching"].label.components(separatedBy: " GESTURES")[0])")
    }

    func test4_Swipes() {
        app.launchEnvironment["KHG_PLAIN"] = "1"
        app.launch()
        XCTAssert(app.webViews.staticTexts["Page one"].waitForExistence(timeout: 60))
        for (what, tap) in [("linked", "Go to the linked page"), ("pushed", "Push a page")] {
            let there = app.webViews.staticTexts[what == "linked" ? "Linked page" : "Pushed page"]
            for (name, swipe) in ways(app) {
                if !there.exists { app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == %@", tap)).firstMatch.tap() }
                XCTAssert(there.waitForExistence(timeout: 10)); sleep(2)
                swipe()
                let back = app.webViews.staticTexts["Page one"].waitForExistence(timeout: 4)
                print("RESULT eachie \(what), \(name): \(back ? "WENT BACK" : "nothing")")
                print("WATCHED \(app.staticTexts["watching"].label)")
            }
            if there.exists { app.terminate(); app.launch(); sleep(5) }
        }
    }
    func test5_Safari() {
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCUIDevice.shared.system.open(URL(string: "https://example.com")!)
        XCTAssert(safari.wait(for: .runningForeground, timeout: 30)); sleep(8)
        let link = safari.webViews.links.firstMatch
        for (name, swipe) in ways(safari) {
            if safari.webViews.staticTexts["Example Domain"].exists { link.tap(); sleep(8) }
            let left = !safari.webViews.staticTexts["Example Domain"].exists
            swipe()
            let back = safari.webViews.staticTexts["Example Domain"].waitForExistence(timeout: 6)
            print("RESULT safari, \(name): \(left ? (back ? "WENT BACK" : "nothing") : "never left the first page")")
        }
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "safari"; shot.lifetime = .keepAlways; add(shot)
    }
    private func ways(_ on: XCUIApplication) -> [(String, () -> Void)] {
        func at(_ x: Double) -> XCUICoordinate { on.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.45)) }
        return [
            ("edge, default", { at(0).press(forDuration: 0, thenDragTo: at(0.9)) }),
            ("edge, held 0.05, slow", { at(0).press(forDuration: 0.05, thenDragTo: at(0.9), withVelocity: .slow, thenHoldForDuration: 0) }),
            ("edge, held 0.1, fast", { at(0).press(forDuration: 0.1, thenDragTo: at(0.9), withVelocity: .fast, thenHoldForDuration: 0) }),
            ("off the screen by 1", { at(0).withOffset(CGVector(dx: -1, dy: 0)).press(forDuration: 0, thenDragTo: at(0.9), withVelocity: .default, thenHoldForDuration: 0) }),
            ("4 points in, fast", { at(0).withOffset(CGVector(dx: 4, dy: 0)).press(forDuration: 0, thenDragTo: at(0.9), withVelocity: .fast, thenHoldForDuration: 0) }),
        ]
    }
}
