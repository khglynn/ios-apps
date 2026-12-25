import StoreKitTest
import XCTest

/// The voting guide opened and used, in the Simulator. kit/bin/simulator runs these in order: the site can't be reached for the
/// ones named NoSignal, and the last of them is on a phone that never had the app. It goes by what a person sees, and nothing
/// here is about one election, so a new one on the site doesn't break it.
final class Checks: XCTestCase {
    private let app = XCUIApplication()
    override func setUp() { continueAfterFailure = false }

    func test1_ItOpensAndSaysThanks() throws {
        // Xcode's own test store, in place of Apple's: the same three tips, with made-up amounts (kit/store/products.mjs).
        let store = try SKTestSession(configurationFileNamed: "Products")
        store.disableDialogs = true
        store.clearTransactions()
        app.launch()
        XCTAssert(words("Where do you vote").waitForExistence(timeout: 90), "the first page never came")
        sleep(3)
        picture("1 opens")
        tap(words("Say thanks"))
        XCTAssert(words("Send the guide to a friend").waitForExistence(timeout: 10), "Say thanks didn't open")
        XCTAssertFalse(words("Buy Kevin a coffee").exists, "the coffee link is in the app")
        let tip = app.webViews.buttons["Leave a monthly tip"].firstMatch
        let sells = tip.waitForExistence(timeout: 20)
        sleep(1)
        picture("2 say thanks")
        XCTAssert(sells, "no tip to leave: did the test store answer?")
        tap(tip)
        XCTAssert(words("It isn’t a political donation").waitForExistence(timeout: 10), "the tip's sheet never came")
        sleep(1)
        picture("3 the tip")
        tap(words("Small monthly tip"))
        XCTAssert(words("Thank you for the coffee").waitForExistence(timeout: 30), "a tip was left and nothing said thanks")
        sleep(1)
        picture("4 thanks")
    }

    func test2_AWholeBallotAndMyPicks() {
        app.launch()
        find("78704", as: "Austin, Texas")
        picture("5 a ballot")
        // Picks from the newspapers, in one tap.
        tap(words("make your own picks"))
        let fill = words("Fill in my ballot with their picks")
        XCTAssert(fill.waitForExistence(timeout: 10), "nowhere to pick from")
        sleep(1)
        tap(fill)
        tap(app.webViews.buttons["Done"].firstMatch)
        XCTAssert(words("Your pick").waitForExistence(timeout: 10), "the picks didn't land")
        sleep(6)                                                 // the line that says so goes by itself
        app.swipeUp(velocity: .slow)
        sleep(2)
        picture("6 my picks")
        tap(words("That’s your whole ballot"))
        sleep(1)
        picture("7 its last page")
        XCUIDevice.shared.press(.home)
        sleep(2)
    }

    func test3_NoSignal_TheSameBallotAndPicksAgain() {
        app.launch()
        XCTAssert(words("Welcome back").waitForExistence(timeout: 60), "the ballot didn't open again with its picks, with no signal")
        XCTAssert(words("Austin").exists)
        sleep(3)
        picture("8 no signal")
    }

    func test4_NoSignal_NeverOpenedBefore() {
        app.launch()
        find("60614", as: "Chicago, Illinois")
        picture("9 first open with no signal")
    }

    /// As a person does it: the number pad has no Enter, and the page puts it away once the ZIP is whole.
    private func find(_ zip: String, as place: String) {
        let box = app.webViews.textFields.firstMatch
        XCTAssert(box.waitForExistence(timeout: 90), "the first page never came")
        sleep(2)
        tap(box)
        box.typeText(zip)
        XCTAssert(words(place).waitForExistence(timeout: 30), "\(zip) didn't find \(place)")
        sleep(1)
        tap(app.webViews.buttons["Show my ballot"].firstMatch)
        XCTAssert(words("That’s your whole ballot").waitForExistence(timeout: 30), "the ballot never opened, or has no end")
        sleep(3)
    }
    private func words(_ some: String) -> XCUIElement { app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", some)).firstMatch }
    /// Scrolls to it first. Then by where it is on the screen: a page's own button can have something of the page's over it.
    private func tap(_ one: XCUIElement) {
        let screen = app.frame
        for _ in 0..<40 {
            guard one.exists else { break }
            let y = one.frame.midY
            if y > 90, y < screen.height - 130 { break }
            // A fling when it's far, a nudge when it's near.
            if y >= screen.height - 130 { app.swipeUp(velocity: y > screen.height * 3 ? .fast : .slow) } else { app.swipeDown(velocity: .slow) }
            sleep(1)
        }
        one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }
    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }
}
