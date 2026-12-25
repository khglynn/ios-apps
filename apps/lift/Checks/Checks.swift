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
            let lift = button("Lift ")
            XCTAssert(lift.waitForExistence(timeout: 90), "Lift's front page never came")
            tap(lift)
            sleep(8)
        }
        XCTAssert(done.waitForExistence(timeout: 60), "the workout didn't open")
        picture("2 a set to do")
        tap(done)
        sleep(5)
        if !siteTells {
            XCTAssert(button("Skip the rest").waitForExistence(timeout: 60), "the set wasn't logged")
            picture("3 resting")
            app.terminate()
            app.launchEnvironment = ["LIFT_REST": "90"]
            app.launch()
        }
        let allow = phone.alerts.buttons["Allow"]                 // asked once, so not on a second go
        if allow.waitForExistence(timeout: 30) { picture("4 asks to ring"); allow.tap(); sleep(2) }
        XCUIDevice.shared.press(.home)
        sleep(2)
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        XCTAssert(words("Rest is over").waitForExistence(timeout: 240), "nothing said the rest was over")
        sleep(2)
        picture("5 rest is over")
    }

    func test2_NoSignal_InTheMiddleOfAWorkout() {
        app.launch()
        painted()
        XCTAssert(button("Set done").waitForExistence(timeout: 90), "it didn't open again with no signal")
        picture("6 no signal")
    }

    func test3_NoSignal_NeverOpenedBefore() {
        app.launch()
        XCTAssert(app.buttons["Try again"].waitForExistence(timeout: 90))
        picture("7 first open with no signal")
    }

    /// Whether the live site has the file that tells the app about a rest: its release lists what it's made of.
    private var siteTells: Bool { (try? String(contentsOf: URL(string: "https://lift.kevinhg.com/release.json")!, encoding: .utf8))?.contains("/app.js") == true }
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
