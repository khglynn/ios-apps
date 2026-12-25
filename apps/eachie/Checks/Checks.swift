import StoreKitTest
import XCTest

/// Eachie opened and used, in the Simulator. kit/bin/simulator runs these in order: eachie.ai can't be reached for the ones named
/// NoSignal, and the last is on a phone that never had the app. The answers are made up (App/MadeUp.swift), so a run costs nothing.
/// Deleting goes to the real eachie.ai, which is how this knows the app can talk to it.
final class Checks: XCTestCase {
    private let app = XCUIApplication()
    override func setUp() { continueAfterFailure = false }

    func test1_AQuestionAndWhoAgrees() {
        open(madeUp: true)
        // A second go at this is on a phone that has already said yes.
        let saidYes = words("Lately").exists
        picture("1 opens")
        type("Is it true you should never wash cast iron with soap?")
        picture("2 typed")
        tap(button("Ask"))
        let asked = words("Before you ask").waitForExistence(timeout: 10)
        XCTAssert(asked || saidYes, "it sent a question without asking first")
        if asked { sayYes() }
        XCTAssert(words("of eight are in").waitForExistence(timeout: 15), "nobody is answering")
        sleep(2)
        picture("4 they come in")
        XCTAssert(words("Grok and DeepSeek").waitForExistence(timeout: 40), "it never said who differs")
        XCTAssert(words("Six to two").exists, "it never said who agrees")
        sleep(2)
        picture("5 who agrees")
        tap(button("Read both"))
        XCTAssert(words("new pan").waitForExistence(timeout: 5), "the ones who differ didn't open")
        sleep(1)
        picture("6 the ones who differ")
        tap(button("Share"))
        sleep(3)
        picture("7 share")
    }
    private func sayYes() {
        for company in ["Anthropic", "OpenAI", "Google", "SpaceXSI", "DeepSeek", "Mistral", "Alibaba", "Meta", "OpenRouter"] { XCTAssert(words(company).exists, "\(company) isn't named before a question goes to it") }
        sleep(1)
        picture("3 it asks first")
        tap(button("OK, ask them"))
    }

    func test2_PutAwayAndComeBack() {
        open(madeUp: true)
        let saidYes = words("Lately").exists
        type("Do houseplants clean the air?")
        tap(button("Ask"))
        if words("Before you ask").waitForExistence(timeout: 5) {
            XCTAssertFalse(saidYes, "it asked for a yes twice")
            sayYes()
        }
        XCTAssert(words("Your question").waitForNonExistence(timeout: 15), "the question didn't go")
        XCUIDevice.shared.press(.home)
        sleep(12)
        app.activate()
        XCTAssert(words("All eight agree").waitForExistence(timeout: 40), "the answer wasn't there on the way back")
        sleep(2)
        picture("8 all eight agree")
        tap(button("Back"))
        XCTAssert(words("working on?").waitForExistence(timeout: 10), "Back didn't go back")
        sleep(1)
        picture("9 lately")
        // The phone's own way back too: a thumb from the edge.
        tap(words("Plants and clean air"))
        XCTAssert(button("Share").waitForExistence(timeout: 10), "an old answer didn't open")
        sleep(1)
        XCTAssert(swipedBack(), "a swipe from the edge didn't go back")
    }
    private func swipedBack() -> Bool {
        for (x, speed) in [(0.0, XCUIGestureVelocity.slow), (0.005, .default), (0.02, .fast)] {
            app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.6)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.6)), withVelocity: speed, thenHoldForDuration: 0.1)
            let back = words("working on?").waitForExistence(timeout: 5)
            print("a swipe from \(x): \(back ? "went back" : "nothing")")
            if back { return true }
            picture("9 after a swipe from \(x)")
        }
        return false
    }

    func test3_OutLoud() {
        open(madeUp: true)
        tap(button("Ask out loud"))
        let phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        var asked = false
        for name in ["10 may it write it down", "11 may it listen"] {
            let yes = phone.alerts.buttons["Allow"].firstMatch
            guard yes.waitForExistence(timeout: 10) else { break }
            asked = true
            picture(name)
            yes.tap()
            sleep(1)
        }
        // iOS asks once. On a second go that wait was longer than it listens for, so it's asked to listen again.
        if !asked, button("Ask out loud").exists { tap(button("Ask out loud")) }
        // The Simulator on GitHub's Macs may have no microphone. Then it says so, and typing still works.
        XCTAssert(button("Stop listening").waitForExistence(timeout: 5) || words("The microphone isn’t available").exists, "it neither listened nor said why not")
        picture("12 out loud")
        sleep(11)
        XCTAssertFalse(button("Stop listening").exists, "it never stopped listening")
        type("Can you still type?")
    }

    func test4_NoSignal_TheAnswersAreStillHere() {
        open(madeUp: false)
        XCTAssert(words("Soap on cast iron").waitForExistence(timeout: 20), "what they asked before is gone")
        type("Is anybody there?")
        tap(button("Ask"))
        XCTAssert(words("No signal").waitForExistence(timeout: 60), "it didn't say there's no signal")
        sleep(1)
        picture("13 no signal")
        tap(words("Soap on cast iron"))
        XCTAssert(words("Six to two").waitForExistence(timeout: 10), "an old answer didn't open")
    }

    func test5_Store_SettingsAndATip() throws {
        // Xcode's own test store, in place of Apple's: the same three tips, with made-up amounts (kit/store/products.mjs).
        let store = try SKTestSession(configurationFileNamed: "Products")
        store.disableDialogs = true
        store.clearTransactions()
        open(madeUp: false)
        tap(button("Settings"))
        XCTAssert(words("Who sees your questions").waitForExistence(timeout: 10), "Settings didn't open")
        let tip = button("Leave a monthly tip")
        let sells = tip.waitForExistence(timeout: 20)
        sleep(1)
        picture("14 settings")
        XCTAssert(sells, "no tip to leave: did the test store answer?")
        tap(tip)
        XCTAssert(words("doesn’t buy more questions").waitForExistence(timeout: 10), "the tip's sheet never came")
        sleep(1)
        picture("15 the tip")
        tap(words("Small monthly tip"))
        XCTAssert(words("Thank you").waitForExistence(timeout: 30), "a tip was left and nothing said thanks")
        sleep(2)
        picture("16 thanks")
    }

    /// The real eachie.ai, from inside the app: what they asked has to go from the server too.
    func test6_DeletingReachesEachie() {
        open(madeUp: false)
        tap(button("Settings"))
        tap(words("Delete everything you’ve asked"))
        tap(button("Delete it all"))
        XCTAssert(words("Deleted, here and on Eachie’s server").waitForExistence(timeout: 30), "the app can't reach eachie.ai")
        sleep(1)
        picture("17 deleted")
    }

    func test7_NoSignal_NeverOpenedBefore() {
        open(madeUp: false)
        picture("18 first open with no signal")
    }

    private func open(madeUp: Bool) {
        if madeUp { app.launchEnvironment["KHG_MADE_UP"] = "1" }
        app.launchEnvironment["KHG_SITE"] = "https://localhost/iphone"   // or it would go and get the live page
        app.launch()
        XCTAssert(words("working on?").waitForExistence(timeout: 60), "the page never came")
        sleep(2)
        if button("Clear").exists { tap(button("Clear")) }        // a question the check before this left half asked
    }
    private func type(_ question: String) {
        let box = app.webViews.textViews.firstMatch
        XCTAssert(box.waitForExistence(timeout: 10), "nowhere to type")
        for go in 1...3 {
            tap(box)
            if app.keyboards.firstMatch.waitForExistence(timeout: 8) { break }
            print("tap \(go) in the box brought no keyboard")
        }
        box.typeText(question)
        // On a busy Mac the letters land one by one after this.
        let all = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", question), object: box)
        XCTAssertEqual(XCTWaiter().wait(for: [all], timeout: 30), .completed, "what was typed isn't in the box")
    }
    private func button(_ name: String) -> XCUIElement { app.webViews.buttons[name].firstMatch }
    private func words(_ some: String) -> XCUIElement { app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", some)).firstMatch }
    /// By where it is on the screen: a page's own button can have something of the page's over it.
    private func tap(_ one: XCUIElement) {
        XCTAssert(one.waitForExistence(timeout: 10), "not there to tap: \(one)")
        one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }
    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }
}
