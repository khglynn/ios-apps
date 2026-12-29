import XCTest

/// Segno opened and played in the Simulator, against the live site. The piano is made up (App/MadeUp.swift), and the app can't tell.
/// kit/bin/simulator runs these in order: the site can't be reached for the ones named NoSignal, and the last of them is on a phone that
/// never had the app.
final class Checks: XCTestCase {
    private let app = XCUIApplication()
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.orientation = .portrait; if testRun?.totalFailureCount ?? 0 > 0 { picture("failed, \(name.filter(\.isLetter))") } }

    func test1_ADigitalPianoPlugsInAndPlays() {
        app.launchEnvironment = ["SEGNO_PIANO": "90"]                    // some go by before a slow Mac's page is listening
        app.launch()
        let bar = opened()
        picture("1 opens")
        let from = bar.label
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap()      // until the live page starts listening without one
        XCTAssert(words("Digital Piano is connected").waitForExistence(timeout: 60), "the page never heard there was a piano")
        picture("2 a piano plugs in")
        for _ in 0..<20 where bar.label == from { sleep(2) }
        sleep(2)
        picture("3 the piano has played")
        XCTAssertNotEqual(bar.label, from, "the piano played and the music stood still")
    }

    func test2_HowDoYouWantToPlay() {
        app.launch()
        _ = opened()
        tap(button("My piano"))
        sleep(3)
        picture("4 how do you want to play")
    }

    /// The live page keeps "A digital piano" from phones until its half of this is out, so what that says to the app is said for it.
    func test2b_BluetoothPianos() {
        app.launchEnvironment = ["SEGNO_PIANO": "find"]
        app.launch()
        _ = opened()
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        if ask.waitForExistence(timeout: 12) { picture("5 asks for Bluetooth"); ask.tap(); sleep(2) }
        XCTAssert(app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'Bluetooth'")).firstMatch.waitForExistence(timeout: 20), "no list of pianos nearby")
        sleep(2)
        picture("6 Bluetooth pianos")
    }

    func test3_OnItsSide() {
        app.launch()
        _ = opened()
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(4)
        picture("7 on its side")
    }

    func test4_NoSignal_WithMusicOpenedBefore() {
        app.launch()
        _ = opened()
        picture("8 no signal")
    }

    func test5_NoSignal_NeverOpenedBefore() {
        app.launch()
        XCTAssert(app.buttons["Try again"].waitForExistence(timeout: 90))
        picture("9 first open with no signal")
    }

    /// Waits for the music, and gives back the button that says which bar it's at.
    private func opened() -> XCUIElement {
        let bar = app.webViews.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'bar ' OR label CONTAINS[c] 'the start'")).firstMatch
        XCTAssert(bar.waitForExistence(timeout: 120), "the music never came")
        sleep(6)                                                 // it runs up to the bar it opens on
        return bar
    }
    /// One that's on or off is a switch to iOS, and not a button.
    private func button(_ name: String) -> XCUIElement { app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] %@", name)).firstMatch }
    private func words(_ some: String) -> XCUIElement { app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", some)).firstMatch }
    /// Where it is on the screen: a page's own button can have something of the page's lying over it.
    private func tap(_ one: XCUIElement) {
        XCTAssert(one.waitForExistence(timeout: 30), "no \(one) to tap")
        one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }
    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }
}
