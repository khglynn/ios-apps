import ActivityKit
import UserNotifications
import UIKit

enum AppFeatures { @MainActor static let all: [Feature] = [RestClock()] }

/// The rest between sets, off the page: a card on the lock screen and in the Dynamic Island, and a notification that buzzes when
/// it's over. Both are handed to iOS as soon as the rest starts, so nothing of ours has to be running when it ends.
@MainActor final class RestClock: NSObject, Feature, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    private var now: Rest?
    private var card = Task {}

    func start() { center.delegate = self }

    func hear(_ message: [String: Any]) {
        guard let said = message["rest"] else { return }
        now = (said as? [String: Any]).flatMap { try? JSONDecoder().decode(Rest.self, from: JSONSerialization.data(withJSONObject: $0)) }
        UIApplication.shared.isIdleTimerDisabled = now != nil      // the screen stays on in the middle of a workout
        // One change to the card at a time, in the order they came.
        card = Task { [now, card] in await card.value; await Self.show(now) }
        Task { [now] in await ring(for: now) }
    }

    private static func show(_ rest: Rest?) async {
        let cards = Activity<RestAttributes>.activities
        guard let rest else { for card in cards { await card.end(nil, dismissalPolicy: .immediate) }; return }
        // Out of date the moment the rest ends, which is when iOS draws it again as "Go".
        let content = ActivityContent(state: rest, staleDate: rest.ends)
        if let card = cards.first(where: { $0.activityState == .active || $0.activityState == .stale }) { await card.update(content) }
        else if ActivityAuthorizationInfo().areActivitiesEnabled { _ = try? Activity.request(attributes: RestAttributes(), content: content) }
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
