import UIKit
import UserNotifications

enum AppFeatures { @MainActor static let all: [Feature] = [RestBell()] }

/// The set that's next, and when the rest before it is over. Lift's page says more than this about a workout under way
/// (site/public/app.js in khglynn/wkt lists all of it); this is what it takes to ring.
private struct Rest: Decodable, Equatable {
    let name: String, line: String
    /// Milliseconds, as a page has them. 0 when no rest is running, or the plan doesn't say how long it is.
    let until: Double
    var ends: Date? { until > 0 ? Date(timeIntervalSince1970: until / 1000) : nil }
}

/// The end of a rest, with the phone locked or another app up: a notification that buzzes and says which set is next. It's handed to
/// iOS as soon as the rest starts, so nothing of ours has to be running when it ends.
@MainActor final class RestBell: NSObject, Feature, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    private var now: Rest?

    func start() {
        center.delegate = self
        #if DEBUG
        // A rest this many seconds long, for the Simulator check, until the live site has the file that tells the app of one
        // (site/public/app.js in khglynn/wkt). Once it does, this can go, and `siteTells` in Checks.swift with it.
        if let seconds = ProcessInfo.processInfo.environment["LIFT_REST"].flatMap(Double.init) {
            hear(["rest": ["name": "Chest Press", "line": "Set 2 of 3, 8 reps", "until": (Date.now.timeIntervalSince1970 + seconds) * 1000]])
        }
        #endif
    }

    func hear(_ message: [String: Any]) {
        guard let said = message["rest"] else { return }
        now = (said as? [String: Any]).flatMap { try? JSONDecoder().decode(Rest.self, from: JSONSerialization.data(withJSONObject: $0)) }
        UIApplication.shared.isIdleTimerDisabled = now != nil      // the screen stays on in the middle of a workout
        Task { [now] in await ring(for: now) }
    }

    private func ring(for rest: Rest?) async {
        center.removePendingNotificationRequests(withIdentifiers: ["rest"])
        center.removeDeliveredNotifications(withIdentifiers: ["rest"])
        guard let rest, let ends = rest.ends else { return }
        // Asked the first time there's a rest to ring for, and he may take a while to answer.
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true, rest == now, ends.timeIntervalSinceNow > 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Rest is over"
        content.body = "\(rest.name), \(rest.line.prefix(1).lowercased() + rest.line.dropFirst())"
        content.sound = .default
        content.interruptionLevel = .timeSensitive               // a Focus for working out would hold it back otherwise
        do {
            try await center.add(UNNotificationRequest(identifier: "rest", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: ends.timeIntervalSinceNow, repeats: false)))
            NSLog("KHG bell: set for %@", "\(ends)")
        } catch { NSLog("KHG bell: iOS wouldn't take it, %@", "\(error)") }
    }

    /// With Lift up the page shows it's over, so it only buzzes.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler show: @escaping (UNNotificationPresentationOptions) -> Void) {
        Task { @MainActor in Buzz.now() }
        show([])
    }
}
