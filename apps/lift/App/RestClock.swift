import ActivityKit
import Foundation

/// The rest between sets, off the page: a card on the lock screen and in the Dynamic Island (apps/lift/Widgets/RestCard.swift). It's
/// handed to iOS as the rest starts, with the time it ends, so nothing of ours has to be running when it does.
@MainActor final class RestClock: Feature {
    private var last = Task {}

    func hear(_ message: [String: Any]) {
        guard let said = message["rest"] else { return }
        let rest = Rest(said)
        // One change to the card at a time, in the order they came.
        last = Task { [last] in await last.value; await Self.show(rest) }
    }

    private static func show(_ rest: Rest?) async {
        let cards = Activity<RestAttributes>.activities
        guard let rest else { for card in cards { await card.end(nil, dismissalPolicy: .immediate) }; return }
        // Out of date the moment the rest ends, which is when iOS draws it again, as LIFT.
        let content = ActivityContent(state: rest, staleDate: rest.ends)
        if let card = cards.first(where: { $0.activityState == .active || $0.activityState == .stale }) { await card.update(content) }
        else if ActivityAuthorizationInfo().areActivitiesEnabled { _ = try? Activity.request(attributes: RestAttributes(), content: content) }
    }
}
