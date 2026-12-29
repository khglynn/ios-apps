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

    /// The page may listen, and is never asked about by its address. The Simulator's web view has a pretend microphone, so iOS's own
    /// two questions, in the words of project.yml, and any real hearing are for a real phone.
    func test3_MadeUp_Listening() {
        openSignedIn()
        tap(button("Talk"))
        XCTAssert(words("heard something").waitForExistence(timeout: 30), "the page isn't allowed to listen, or heard nothing")
        XCTAssertFalse(phone.alerts.firstMatch.exists || app.alerts.firstMatch.exists, "it asked for the page by its address")
        picture("4 listening")
        tap(button("Talk"))
        XCTAssert(words("stopped").waitForExistence(timeout: 20), "a second tap didn't stop it")
    }

    /// The Simulator has photos and no camera, so this picks one. Taking one is for a real phone.
    func test4_MadeUp_Photo() {
        openSignedIn()
        tap(app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Add photos'")).firstMatch)
        let library = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Photo Library'")).firstMatch
        XCTAssert(library.waitForExistence(timeout: 20), "no menu of where the photo comes from")
        picture("5 where from")
        library.tap()
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch
        XCTAssert(photo.waitForExistence(timeout: 60), "the photos never came")
        sleep(2)
        tap(photo)
        sleep(2)
        picture("6 picked")
        tap(app.buttons.matching(NSPredicate(format: "label IN {'Add', 'Done'}")).firstMatch)
        XCTAssert(words("Sent 1: JPEG whole").waitForExistence(timeout: 60), "the photo didn't reach the site")
        picture("7 sent")
    }

    func test5_MadeUp_AFile() {
        openSignedIn()
        // With the sign-in run out, what comes back is the door, and that isn't the file.
        tap(button("End the sign-in"))
        XCTAssert(words("Signed out").waitForExistence(timeout: 20))
        tap(app.webViews.links["Take the list"])
        let told = app.alerts["That file didn’t come"]
        XCTAssert(told.waitForExistence(timeout: 40), "it said nothing about the file")
        picture("8 no file, signed out")
        told.buttons["OK"].tap()
        signIn()

        tap(app.webViews.links["Take the list"])
        XCTAssert(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'made-up-list'")).firstMatch.waitForExistence(timeout: 40), "the share sheet never came")
        picture("9 a file")
    }

    /// What's left, how a meal sat, and a tap on it. The numbers and the faces are made up.
    func test6_MadeUp_TheWidgets() {
        openSignedIn()
        addWidget(of: "Gut", size: 1, as: "11 what's left, wide")
        addWidget(of: "Gut", size: 0, as: "12 what's left, small")
        app.activate()
        tap(button("Over"))
        XCTAssert(button("Over, said").waitForExistence(timeout: 10))
        putAway()
        picture("13 over")
        openSignedIn()
        tap(button("A meal has sat"))
        XCTAssert(button("A meal has sat, said").waitForExistence(timeout: 10))
        for _ in 1...2 { XCUIDevice.shared.press(.home); sleep(3) }      // the first goes to the page Gut's icon is on, the second to the widgets'
        picture("14 how did it sit")
        let good = phone.descendants(matching: .any).matching(NSPredicate(format: "label == 'Good'")).firstMatch
        XCTAssert(good.waitForExistence(timeout: 10), "nothing to answer with")
        good.tap()
        XCTAssert(words("It sat good").waitForExistence(timeout: 30), "the answer didn't reach the page")
    }

    func test7_NoSignal() {
        app.launch()
        XCTAssert(app.buttons["Try again"].waitForExistence(timeout: 90))
        picture("10 no signal")
    }

    /// A Simulator can still be signed in from the check before, even with the app taken off it and put back.
    private func backToTheDoor() {
        guard words("Signed in").waitForExistence(timeout: 25) else { return }
        tap(button("End the sign-in"))
        XCTAssert(words("Signed out").waitForExistence(timeout: 20))
        tap(button("Reload"))
    }
    private func openSignedIn() {
        app.launch()
        if !words("Signed in").waitForExistence(timeout: 40) { signIn() }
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
    private func words(_ some: String) -> XCUIElement { app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", some)).firstMatch }
    private func button(_ name: String) -> XCUIElement { app.webViews.buttons[name].firstMatch }
    /// Where it is on the screen: a page's own button can have something of the page's lying over it.
    private func tap(_ one: XCUIElement) {
        XCTAssert(one.waitForExistence(timeout: 20), "nothing to tap: \(one)")
        one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }
    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }
}
