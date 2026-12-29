import XCTest

/// Lift opened and trained in, in the Simulator, against the live site. kit/bin/simulator runs these in order: the site can't be
/// reached for the ones named NoSignal, and the last of them is on a phone that never had the app.
final class Checks: XCTestCase {
    private let app = XCUIApplication(), phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { if testRun?.totalFailureCount ?? 0 > 0 { picture("failed, \(name.filter(\.isLetter))") } }

    func test1_ASetAndItsRest() {
        app.launch()
        painted()
        picture("1 opens")
        let done = button("Set done")
        if !done.exists {                                         // on a second go it may open in the workout it began
            let go = button("Let’s do it")
            XCTAssert(go.waitForExistence(timeout: 90), "Lift's front page never came")
            tap(go)
            sleep(8)
        }
        XCTAssert(done.waitForExistence(timeout: 60), "the workout didn't open")
        picture("2 a set to do")
        tap(done)
        sleep(5)
        let allow = phone.alerts.buttons["Allow"]                 // asked once, so not on a second go
        if allow.waitForExistence(timeout: 30) { picture("4 asks to ring"); allow.tap(); sleep(2) }
        XCUIDevice.shared.press(.home)
        sleep(2)
        lock()
        picture("5 the card, with no picture yet")
        XCTAssert(words("Rest is over").waitForExistence(timeout: 240), "nothing said the rest was over")
        sleep(2)
        picture("6 rest is over")
    }

    /// The card with its animal on it, on the lock screen and in the Dynamic Island, and the widget. What the page says for them is
    /// made up (App/MadeUp.swift), so this rest is one the check has time to look at.
    func test2_TheCardAndTheWidget() {
        app.launchEnvironment = ["LIFT_MADE_UP": "1"]
        app.launch()
        XCTAssert(app.webViews.buttons["All said"].waitForExistence(timeout: 180), "the page never printed the pictures")
        let allow = phone.alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        island(as: "7 the island")
        lock()
        picture("8 the card")
        let always = phone.buttons["Allow"]                       // asked under the first card
        if always.waitForExistence(timeout: 3) { always.tap(); sleep(1); picture("8 the card, allowed") }
        XCTAssert(words("Rest is over").waitForExistence(timeout: 240), "nothing said the rest was over")
        sleep(3)
        picture("9 the card says LIFT")
        XCUIDevice.shared.press(.home)
        sleep(2)
        picture("9 the island says LIFT")
        addWidget(of: "Lift", size: 1, as: "10 the wide widget")
        addWidget(of: "Lift", size: 0, as: "11 the small widget")
        lookOnTheLockScreen(for: "Lift", as: "14 the lock screen's widget")
    }

    func test3_NoSignal_InTheMiddleOfAWorkout() {
        app.launch()
        painted()
        XCTAssert(button("Set done").waitForExistence(timeout: 90), "it didn't open again with no signal")
        picture("12 no signal")
    }

    func test4_NoSignal_NeverOpenedBefore() {
        app.launch()
        XCTAssert(app.buttons["Try again"].waitForExistence(timeout: 90))
        picture("13 first open with no signal")
    }

    /// Until there's a picture on the screen, two minutes at most. It's looked at and not asked: a page still busy opening on a slow
    /// machine of GitHub's answers no question in time, and that ends a test. A plain screen makes a small file.
    private func painted() {
        for _ in 0..<40 { if XCUIScreen.main.screenshot().pngRepresentation.count > 600_000 { break }; sleep(3) }
        sleep(10)
    }
    /// A button of the page's, by how its name starts. iOS has the name as it's painted, and Lift paints most of them in capitals.
    private func button(_ name: String) -> XCUIElement { app.webViews.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", name)).firstMatch }
    /// Where it is on the screen: a page's own button can have something of the page's lying over it.
    private func tap(_ one: XCUIElement) { one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
    private func words(_ some: String) -> XCUIElement { phone.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", some)).firstMatch }
    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }
}
