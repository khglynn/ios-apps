import XCTest

/// The voting guide opened and used, in the Simulator. kit/bin/simulator runs these in order: the site can't be reached for the
/// ones named NoSignal, and the last of them is on a phone that never had the app.
final class Checks: XCTestCase {
    private let app = XCUIApplication()
    override func setUp() { continueAfterFailure = false }

    func test1_ABallot() {
        app.launch()
        find("78704", as: "Austin")
        picture("2 a ballot")
        app.swipeUp(velocity: .slow)
        sleep(2)
        picture("3 its races")
    }

    func test2_NoSignal_TheSameBallotAgain() {
        app.launch()
        XCTAssert(words("Austin").waitForExistence(timeout: 60), "the ballot didn't open again with no signal")
        sleep(3)
        picture("4 no signal")
    }

    func test3_NoSignal_NeverOpenedBefore() {
        app.launch()
        find("60614", as: "Chicago")
        picture("5 first open with no signal")
    }

    private func find(_ zip: String, as place: String) {
        let box = app.webViews.textFields.firstMatch
        XCTAssert(box.waitForExistence(timeout: 90), "the first page never came")
        sleep(2)
        if zip == "78704" { picture("1 opens") }
        tap(box)
        box.typeText(zip)
        XCTAssert(words(place).waitForExistence(timeout: 30), "\(zip) didn't find \(place)")
        // The keyboard can cover the button; the page's own Enter does the same.
        box.typeText("\n")
        XCTAssert(words("Your ballot").waitForExistence(timeout: 30), "the ballot never opened")
        sleep(3)
    }
    private func words(_ some: String) -> XCUIElement { app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", some)).firstMatch }
    private func tap(_ one: XCUIElement) { one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }
}
