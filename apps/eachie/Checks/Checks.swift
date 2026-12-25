import StoreKitTest
import XCTest

/// Thrown away after one run: the app's own half, against a stand-in page (.try).
final class Checks: XCTestCase {
    private let app = XCUIApplication()
    override func setUp() { continueAfterFailure = true }

    func test1_OpensSharesAndMadeUp() {
        app.launchEnvironment["KHG_MADE_UP"] = "1"
        app.launch()
        XCTAssert(words("app://eachie.ai/").waitForExistence(timeout: 60), "the page never came, or isn't at the top")
        picture("1 opens")
        app.webViews.buttons["Ask the made-up eight"].firstMatch.tap()
        XCTAssert(words("came back with 9 parts").waitForExistence(timeout: 30), "the made-up answers didn't come")
        picture("2 made up")
        app.webViews.buttons["Share"].firstMatch.tap()
        sleep(4)
        picture("3 share")
    }
    func test2_OutLoud() {
        app.launch()
        XCTAssert(words("app://eachie.ai/").waitForExistence(timeout: 60))
        app.webViews.buttons["Ask out loud"].firstMatch.tap()
        let phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for n in 1...2 {
            let there = phone.alerts.firstMatch.waitForExistence(timeout: 10)
            picture("4 alert \(n)")
            guard there else { break }
            print("ALERT \(n):", phone.alerts.firstMatch.label, phone.alerts.buttons.allElementsBoundByIndex.map(\.label))
            phone.alerts.buttons.element(boundBy: phone.alerts.buttons.count - 1).tap()
            sleep(1)
        }
        sleep(3)
        picture("5 listening")
        XCTAssert(words("heard").waitForExistence(timeout: 20), "it never said it was done")
        picture("6 heard")
        XCTAssert(app.state == .runningForeground, "it closed")
    }
    func test3_Tip() throws {
        let store = try SKTestSession(configurationFileNamed: "Products")
        store.disableDialogs = true
        store.clearTransactions()
        app.launch()
        let tip = app.webViews.buttons["Leave a monthly tip"].firstMatch
        XCTAssert(tip.waitForExistence(timeout: 30), "no tip to leave")
        picture("7 tip")
        tip.tap()
        sleep(2)
        picture("8 the sheet")
    }
    func test4_NoSignal_NeverOpenedBefore() {
        app.launch()
        XCTAssert(words("app://eachie.ai/").waitForExistence(timeout: 60), "no page with no signal on a first open")
        picture("9 no signal")
    }
    private func words(_ some: String) -> XCUIElement { app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", some)).firstMatch }
    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }
}
