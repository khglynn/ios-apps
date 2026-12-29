import ActivityKit
import UIKit

/// A question on its way, off the page: on the lock screen and in the Dynamic Island (Widgets/RoundCard.swift). The page tells it
/// `{round: {id, question, who, stage, lead, phone, makers}}` at every change, and `{round: null}` when there's nothing to follow.
///
/// iOS stops the page the moment Eachie is put away, and gives the app about half a minute more. For that long this asks eachie's
/// server how the round is getting on. An answer takes about a minute, so often the card's last word is to tap for it.
@MainActor final class RoundCard: Feature {
    private var round: Round?, asker: Asker?
    private var last = Task {}, following: Task<Void, Never>?
    /// iOS tells an app that's running the moment a phone with a passcode locks, and never tells a card.
    private var locked = false

    func start() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.follow() } }
        center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.back() } }
        center.addObserver(forName: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.locks(true) } }
        center.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.locks(false) } }
    }
    private func locks(_ now: Bool) {
        locked = now
        if round != nil { show(again: true) }
    }

    func hear(_ message: [String: Any]) {
        guard let said = message["round"] else { return }
        let data = (said as? [String: Any]).flatMap { JSONSerialization.isValidJSONObject($0) ? try? JSONSerialization.data(withJSONObject: $0) : nil }
        round = data.flatMap { try? JSONDecoder().decode(Round.self, from: $0) }
        asker = data.flatMap { try? JSONDecoder().decode(Asker.self, from: $0) }
        show()
    }

    /// They're looking at it, so a round that's over needs no card.
    private func back() {
        following?.cancel()
        following = nil
        if round?.waits != true { round = nil; show() }
    }

    private func follow() {
        guard following == nil, round?.waits == true, let asker else { return }
        let app = UIApplication.shared, more = app.beginBackgroundTask(withName: "the answer")
        following = Task {
            while !Task.isCancelled, let now = round, now.waits, app.backgroundTimeRemaining > 10 {      // a look and the wait after it take 7 at the most
                if let next = await Self.look(now, asker), !Task.isCancelled, next != now { round = next; show() }
                try? await Task.sleep(for: .seconds(2))
            }
            if !Task.isCancelled, round?.waits == true { round?.stage = "left"; show() }
            if !Task.isCancelled { following = nil }         // back() began again without it otherwise
            await last.value
            app.endBackgroundTask(more)
        }
    }

    private static func look(_ round: Round, _ asker: Asker) async -> Round? {
        #if DEBUG
        if ProcessInfo.processInfo.environment["KHG_MADE_UP"] != nil { return MadeUp.next(round) }
        #endif
        guard var parts = URLComponents(url: App.site, resolvingAgainstBaseURL: false) else { return nil }
        parts.path = "/api/iphone"
        parts.queryItems = [URLQueryItem(name: "session", value: round.id)]
        var asks = URLRequest(url: parts.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        asks.setValue(asker.phone, forHTTPHeaderField: "X-Device-ID")
        guard let (data, answer) = try? await URLSession.shared.data(for: asks), (answer as? HTTPURLResponse)?.statusCode == 200,
              let file = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return round.after(file, makers: asker.makers)
    }

    /// One change to the card at a time, in the order they came. `again` is the same news, so it doesn't buzz for it twice.
    private func show(again: Bool = false) {
        let away = UIApplication.shared.applicationState == .background
        // Done with Eachie open: it's on the screen already.
        let round = self.round.flatMap { $0.waits || away ? $0 : nil }.map { locked || !UIApplication.shared.isProtectedDataAvailable ? $0.hushed : $0 }
        last = Task { [last] in await last.value; await Self.put(round, buzz: away && round?.stage == "done" && !again) }
    }
    private static func put(_ round: Round?, buzz: Bool) async {
        let cards = Activity<RoundAttributes>.activities
        guard var round else { for card in cards { await card.end(nil, dismissalPolicy: .immediate) }; return }
        round.question = String(round.question.prefix(160))      // iOS turns away a card with more than 4 KB on it
        round.lead = round.lead.map { String($0.prefix(240)) }
        let content = ActivityContent(state: round, staleDate: nil)
        if let card = cards.first(where: { $0.activityState == .active }) {
            await card.update(content, alertConfiguration: buzz ? AlertConfiguration(title: "\(round.line)", body: "\(round.quiet ?? "")", sound: .default) : nil)
        } else if round.waits, ActivityAuthorizationInfo().areActivitiesEnabled { _ = try? Activity.request(attributes: RoundAttributes(), content: content) }
    }
}
