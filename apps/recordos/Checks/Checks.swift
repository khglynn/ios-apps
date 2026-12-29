import XCTest

/// Record OS opened in the Simulator, and its record a day put on the Home Screen and played from there. Nobody signs in to Spotify from
/// here, so the wall is Kevin's, as it is for anyone who hasn't yet. kit/bin/simulator runs these in order: those named MadeUp use the page
/// as it's about to be (made-up/site.py), and the last is on a phone that never had the app, with the site out of reach.
final class Checks: XCTestCase {
    private let app = XCUIApplication(), phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { if testRun?.totalFailureCount ?? 0 > 0 { take("failed, \(name.filter(\.isLetter))") } }

    func test1_MadeUp_TheWall() {
        app.launch()
        let menu = button("RECORD OS")
        XCTAssert(menu.waitForExistence(timeout: 120), "the wall never came")
        sleep(15)                                                 // it says the records a few seconds in, with their covers
        take("1 opens on the wall")
        tap(menu)
        XCTAssert(words("Bug or Idea").waitForExistence(timeout: 10), "no way to say what's wrong with it")
        take("2 the menu")
    }

    func test2_MadeUp_ARecordOnTheHomeScreen() {
        app.launch()
        XCTAssert(button("RECORD OS").waitForExistence(timeout: 120))
        sleep(12)
        addWidget(of: "Record OS", size: 2, as: "3 today’s record")
        let play = phone.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Play '")).firstMatch
        XCTAssert(play.waitForExistence(timeout: 20), "the widget has no record to play\n\(phone.debugDescription)")
        let record = String(play.label.dropFirst("Play ".count))
        let cover = phone.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Cover of \(record)")).firstMatch
        XCTAssert(cover.waitForExistence(timeout: 10), "\(record) has no cover\n\(phone.debugDescription)")
        play.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssert(app.wait(for: .runningForeground, timeout: 20), "Play didn't open Record OS")
        XCTAssert(words("PLAYBACK REQUIRES YOUR SPOTIFY").waitForExistence(timeout: 30), "\(record) wasn't asked for")
        XCTAssert(words(record).exists, "it's another record than \(record)")
        take("4 played from the Home Screen")
    }

    func test3_MadeUp_TheOtherSizes() {
        addWidget(of: "Record OS", size: 1, as: "5 the wide one")
        addWidget(of: "Record OS", size: 0, as: "6 the small one")
    }

    func test4_NoSignal_NeverOpened() {
        app.launch()
        XCTAssert(app.buttons["Try again"].waitForExistence(timeout: 90))
        take("7 first open with no signal")
    }

    private func button(_ name: String) -> XCUIElement { app.webViews.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", name)).firstMatch }
    private func words(_ some: String) -> XCUIElement { app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", some)).firstMatch }
    /// Where it is on the screen: a page's own button can have something of the page's lying over it.
    private func tap(_ one: XCUIElement) { one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
}
