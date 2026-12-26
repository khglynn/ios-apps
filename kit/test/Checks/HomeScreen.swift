import XCTest

/// An app's icon where people meet it: the Home Screen, in light and in dark. It can't say whether the icon looks right, only that
/// it's there. That's what the pictures are for. kit/bin/simulator runs it last, for every app, and tells it the app's name.
final class HomeScreen: XCTestCase {
    func testItsIcon() throws {
        let name = try XCTUnwrap(ProcessInfo.processInfo.environment["KHG_NAME"], "kit/bin/simulator didn't say which app")
        let phone = XCUIApplication(bundleIdentifier: "com.apple.springboard"), before = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = before }
        XCUIApplication().launch()                              // so it's on the phone
        XCUIDevice.shared.press(.home)
        let icon = phone.icons[name].firstMatch
        XCTAssert(icon.waitForExistence(timeout: 20), "\(name) isn't on the Home Screen")
        for _ in 1...4 where !icon.isHittable { phone.swipeLeft(); sleep(1) }
        XCTAssert(icon.isHittable, "\(name) is on no page of the Home Screen")
        for (look, says) in [(XCUIDevice.Appearance.light, "light"), (.dark, "dark")] {
            XCUIDevice.shared.appearance = look
            sleep(3)
            keep(XCUIScreen.main.screenshot(), "icon on the Home Screen, \(says)")
        }
    }
    private func keep(_ shot: XCUIScreenshot, _ name: String) {
        let picture = XCTAttachment(screenshot: shot)
        picture.name = name; picture.lifetime = .keepAlways
        add(picture)
    }
}
