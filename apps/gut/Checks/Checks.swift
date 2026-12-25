import XCTest

/// Gut opened in the Simulator. Nobody signs in to the real site from here: the first check only looks at its door, and those named
/// MadeUp use a site that isn't Gut, at Gut's address, which asks the app for the same things (made-up/site.py).
final class Checks: XCTestCase {
    private let app = XCUIApplication(), phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    override func setUp() { continueAfterFailure = false }

    /// The real door opens in the app, and Google's button says why it can't be used here. Nothing is typed. No picture: this repo
    /// is public.
    func test1_NeverOpened_TheRealDoor() {
        app.launch()
        XCTAssert(button("Send login code").waitForExistence(timeout: 90), "the door never came, or it opened in the browser")
        tap(app.webViews.links.matching(NSPredicate(format: "label CONTAINS 'Google'")).firstMatch)
        let told = app.alerts["That one only works in a browser"]
        XCTAssert(told.waitForExistence(timeout: 20), "Google's button said nothing")
        told.buttons["OK"].tap()
        XCTAssert(button("Send login code").waitForExistence(timeout: 10), "the door went away")
        XCTAssertEqual(app.state, .runningForeground)
    }

    func test2_MadeUp_NeverOpened_SigningIn() {
        app.launch()
        backToTheDoor()
        signIn(picture: "1 the door")
        picture("2 signed in")

        putAway()
        app.launch()
        XCTAssert(words("Signed in").waitForExistence(timeout: 60), "closing the app signed out")
        XCTAssert(words("This phone was here before").exists, "what the page keeps on the phone is gone")

        tap(button("End the sign-in"))
        XCTAssert(words("Signed out").waitForExistence(timeout: 20))
        picture("3 the sign-in ran out")
        tap(button("Reload"))
        signIn()
        XCTAssert(words("This phone was here before").waitForExistence(timeout: 10), "signing in again lost what the page keeps on the phone")
    }

    /// iOS asks once for each, in the app's words, and the page never asks for itself.
    func test3_MadeUp_NeverOpened_Listening() {
        app.launch()
        backToTheDoor()
        signIn()
        tap(button("Talk"))
        var asked: [String] = []
        while asked.count < 3, phone.alerts.firstMatch.waitForExistence(timeout: 25) {
            let alert = phone.alerts.firstMatch
            asked.append(alert.label + " / " + alert.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " / "))
            picture("4 iOS asks \(asked.count)")
            alert.buttons.matching(NSPredicate(format: "label IN {'Allow', 'OK'}")).firstMatch.tap()
            sleep(2)
        }
        note("what iOS asked", asked.joined(separator: "\n"))
        XCTAssertFalse(app.alerts.firstMatch.exists, "the page asked for itself")
        sleep(5)
        picture("5 listening")
        note("what the page heard", heard())
        XCTAssertEqual(asked.count, 2, "\(asked)")
        XCTAssertFalse(heard().contains("allowed"), heard())
        XCTAssert(heard().contains("Listening"), heard())

        putAway()
        app.launch()
        XCTAssert(words("Signed in").waitForExistence(timeout: 60))
        tap(button("Talk"))
        sleep(8)
        picture("6 listening again")
        note("what the page heard again", heard())
        XCTAssertFalse(phone.alerts.firstMatch.exists || app.alerts.firstMatch.exists, "asked again")
        XCTAssert(heard().contains("Listening"), heard())
    }

    /// The Simulator has photos and no camera, so this picks one. Taking one is for a real phone.
    func test4_MadeUp_Photo() {
        app.launch()
        XCTAssert(words("Signed in").waitForExistence(timeout: 60))
        tap(app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Add photos'")).firstMatch)
        let library = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Photo Library'")).firstMatch
        XCTAssert(library.waitForExistence(timeout: 20), "no menu of where the photo comes from")
        picture("7 where from")
        library.tap()
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch
        XCTAssert(photo.waitForExistence(timeout: 60), "the photos never came")
        sleep(2)
        tap(photo)
        sleep(2)
        picture("8 picked")
        tap(app.buttons.matching(NSPredicate(format: "label IN {'Add', 'Done'}")).firstMatch)
        XCTAssert(words("Sent 1: JPEG whole").waitForExistence(timeout: 60), "the photo didn't reach the site")
        picture("9 sent")
    }

    func test5_MadeUp_AFile() {
        app.launch()
        XCTAssert(words("Signed in").waitForExistence(timeout: 60))
        // With the sign-in run out, what comes back is the door's page, and that isn't his file.
        tap(button("End the sign-in"))
        XCTAssert(words("Signed out").waitForExistence(timeout: 20))
        tap(app.webViews.links["Take the list"])
        let told = app.alerts["That file didn’t come"]
        XCTAssert(told.waitForExistence(timeout: 40), "it said nothing about the file")
        told.buttons["OK"].tap()
        tap(button("Reload"))
        signIn()

        tap(app.webViews.links["Take the list"])
        XCTAssert(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'made-up-list'")).firstMatch.waitForExistence(timeout: 40), "the share sheet never came")
        picture("10 a file")
    }

    func test6_NoSignal() {
        app.launch()
        XCTAssert(app.buttons["Try again"].waitForExistence(timeout: 90))
        picture("11 no signal")
    }

    /// A Simulator can still be signed in from the check before, even with the app taken off it and put back.
    private func backToTheDoor() {
        guard words("Signed in").waitForExistence(timeout: 25) else { return }
        tap(button("End the sign-in"))
        XCTAssert(words("Signed out").waitForExistence(timeout: 20))
        tap(button("Reload"))
    }
    /// Through the made-up door, as far as the page behind it.
    private func signIn(picture name: String? = nil) {
        XCTAssert(button("Send login code").waitForExistence(timeout: 90), "the door never came, or it opened in the browser")
        if let name { picture(name) }
        type("someone@example.com\n")
        XCTAssert(button("Sign in").waitForExistence(timeout: 30), "no place for the code")
        sleep(2)
        type("123456")
        tap(button("Sign in"))
        XCTAssert(words("Signed in").waitForExistence(timeout: 60), "the cookie didn't reach the page")
    }
    /// Home, a moment for the phone to write things down, then closed.
    private func putAway() {
        XCUIDevice.shared.press(.home)
        sleep(4)
        app.terminate()
    }
    private func type(_ text: String) {
        let box = app.webViews.textFields.firstMatch
        XCTAssert(box.waitForExistence(timeout: 20))
        tap(box)
        XCTAssert(app.keyboards.firstMatch.waitForExistence(timeout: 20), "no keyboard")
        box.typeText(text)
    }
    private func heard() -> String {
        for start in ["Listening", "error", "Not listening", "This page can't"] where words(start).exists { return words(start).label }
        return "nothing"
    }
    private func words(_ some: String) -> XCUIElement { app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", some)).firstMatch }
    private func button(_ name: String) -> XCUIElement { app.webViews.buttons[name].firstMatch }
    /// Where it is on the screen: a page's own button can have something of the page's lying over it.
    private func tap(_ one: XCUIElement) {
        XCTAssert(one.waitForExistence(timeout: 20), "nothing to tap: \(one)")
        one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }
    private func note(_ name: String, _ text: String) {
        let one = XCTAttachment(string: text)
        one.name = name; one.lifetime = .keepAlways
        add(one)
    }
    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }
}
