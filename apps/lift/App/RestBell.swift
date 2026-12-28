import UIKit
import UserNotifications

enum AppFeatures {
    #if DEBUG
    @MainActor static let all: [Feature] = [RestBell(), RestClock(), Glances(), MadeUp()]
    #else
    @MainActor static let all: [Feature] = [RestBell(), RestClock(), Glances()]
    #endif
}

/// The end of a rest, with the phone locked or another app up: a notification that buzzes and says which set is next. It's handed to
/// iOS as soon as the rest starts, so nothing of ours has to be running when it ends.
@MainActor final class RestBell: NSObject, Feature, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    private var now: Rest?

    func start() { center.delegate = self }

    func hear(_ message: [String: Any]) {
        guard let said = message["rest"] else { return }
        now = Rest(said)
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
        try? await center.add(UNNotificationRequest(identifier: "rest", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: ends.timeIntervalSinceNow, repeats: false)))
    }

    /// With Lift up the page shows it's over, so it only buzzes.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler show: @escaping (UNNotificationPresentationOptions) -> Void) {
        Task { @MainActor in Buzz.now() }
        show([])
    }
}
