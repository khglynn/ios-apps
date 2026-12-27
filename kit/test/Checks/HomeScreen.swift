import XCTest

/// An app's icon where people meet it: the Home Screen. It can't say whether the icon looks right, only that it's there. That's what
/// the picture is for. It's the plain icon: dark and tinted ones are picked in the Home Screen's own Customize menu, and the phone's
/// dark mode doesn't change them, so kit/bin/simulator reads those out of the built app. It runs this last, for every app, and tells
/// it the app's name.
final class HomeScreen: XCTestCase {
    func testItsIcon() throws {
        let name = try XCTUnwrap(ProcessInfo.processInfo.environment["KHG_NAME"], "kit/bin/simulator didn't say which app")
        let phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIApplication().launch()                              // so it's on the phone
        XCUIDevice.shared.press(.home)
        let icon = phone.icons[name].firstMatch
        XCTAssert(icon.waitForExistence(timeout: 20), "\(name) isn't on the Home Screen")
        for _ in 1...4 where !icon.isHittable { phone.swipeLeft(); sleep(1) }
        XCTAssert(icon.isHittable, "\(name) is on no page of the Home Screen")
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = "icon on the Home Screen"; picture.lifetime = .keepAlways
        add(picture)
    }
}
