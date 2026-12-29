import UIKit
import UserNotifications

enum AppFeatures { @MainActor static let all: [Feature] = [Filing()] }

/// A purchase on the lock screen, filed from there: hold it, tap the category, done, and nothing opens. The page says which purchase and what
/// it looks like, and asks later what became of it:
///
///     {purchase: {id, payee, amount, looks, other}}   → `purchase-sent`, {seconds}: until it comes, or 0 when notifications are off
///     {purchase: "settings"}                            this app's page in Settings, to turn them on
///     {filings: true}                                 → `filings`, {filings: [{id, category}]}. No category is "Pick another"
///     {heard: ["1"]}                                    those have been dealt with, and aren't said again
///
/// `purchase-filed` tells a page that's up there's something to ask for. A page that isn't asks the next time it's looked at, so what was
/// done on the lock screen is kept until a page says it heard.
@MainActor final class Filing: NSObject, Feature, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    private let kept = URL.applicationSupportDirectory.appending(path: "unheard.json")
    private var unheard: [[String: String]] {
        get { (try? Data(contentsOf: kept)).flatMap { try? JSONDecoder().decode([[String: String]].self, from: $0) } ?? [] }
        set {
            try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            try? JSONEncoder().encode(newValue).write(to: kept, options: .atomic)
        }
    }
    /// The one being handed to iOS. The next waits for it: each reads what the last one left.
    private var adding: Task<Void, Never>?

    func start() { center.delegate = self }

    func hear(_ message: [String: Any]) {
        if message["filings"] != nil { Page.tell("filings", ["filings": unheard]) }
        if let heard = message["heard"] as? [String], !heard.isEmpty {
            unheard.removeAll { heard.contains($0["id"] ?? "") }
            center.removeDeliveredNotifications(withIdentifiers: ["filed"])      // the page has it now, so it's too late to take it back from there
        }
        if message["purchase"] as? String == "settings", let settings = URL(string: UIApplication.openNotificationSettingsURLString) {
            UIApplication.shared.open(settings)
        } else if let one = Purchase(message["purchase"]) {
            Task { await send(one, in: 8) }                                      // long enough to lock the phone
        }
    }

    private func send(_ one: Purchase, in seconds: Int?) async {
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return Page.tell("purchase-sent", ["seconds": 0]) }
        let content = UNMutableNotificationContent()
        content.title = "\(one.payee), \(one.amount)"
        content.body = "Looks like \(one.looks)."
        content.sound = .default
        content.userInfo = one.said
        // What its buttons say is this purchase's own, so each has a category to itself.
        await add(content, as: "purchase-\(one.id)", with: one.answers, in: seconds)
        if let seconds { Page.tell("purchase-sent", ["seconds": seconds]) }
    }
    private func add(_ content: UNMutableNotificationContent, as name: String, with answers: [UNNotificationAction], in seconds: Int?) async {
        let this = Task { [adding, center] in
            await adding?.value
            // The buttons of those still waiting or on show are kept, and the rest go.
            let up = await center.deliveredNotifications().map(\.request) + center.pendingNotificationRequests()
            let used = Set(up.map(\.content.categoryIdentifier))
            let others = await center.notificationCategories().filter { $0.identifier != name && used.contains($0.identifier) }
            center.setNotificationCategories(others.union([UNNotificationCategory(identifier: name, actions: answers, intentIdentifiers: [])]))
            content.categoryIdentifier = name
            let when = seconds.map { UNTimeIntervalNotificationTrigger(timeInterval: Double($0), repeats: false) }
            try? await center.add(UNNotificationRequest(identifier: name, content: content, trigger: when))
        }
        adding = this
        await this.value
    }

    /// iOS starts the app for a category without showing it, and gives it a few seconds.
    private func answered(_ what: String, _ one: Purchase) async {
        switch what {
        case "looks": await file(one, in: one.looks)
        case "other": await file(one, in: one.other ?? one.looks)
        case "later": break                                                      // it's still in the pile
        case "back":
            unheard.removeAll { $0["id"] == one.id }
            await send(one, in: nil)
        default:                                                                 // "Pick another", or a tap on the purchase itself
            note(["id": one.id])
            Page.tell("purchase-filed", [:])
        }
    }
    /// The last thing done with a purchase is the one that counts.
    private func note(_ filing: [String: String]) { unheard = unheard.filter { $0["id"] != filing["id"] } + [filing] }
    private func file(_ one: Purchase, in category: String) async {
        note(["id": one.id, "category": category])
        // With ynai up, the page shows it at once. Anything short of up (on its way out, or under Notification Center) may not be seen.
        guard UIApplication.shared.applicationState != .active else { return Page.tell("purchase-filed", [:]) }
        // A tap on the lock screen shows nothing of itself, and it can be the wrong one. This comes without a sound or a lit screen.
        let content = UNMutableNotificationContent()
        content.title = "Stamped!"
        content.body = "\(one.payee) is in \(category)."
        content.interruptionLevel = .passive
        #if DEBUG
        if ProcessInfo.processInfo.environment["YNAI_LOUD"] != nil { content.interruptionLevel = .active }      // for its check to hold
        #endif
        content.userInfo = one.said
        await add(content, as: "filed", with: [UNNotificationAction(identifier: "back", title: "Whoops, go back", options: .authenticationRequired)], in: nil)
        Page.tell("purchase-filed", [:])                                         // in case it was opened meanwhile
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let asked = response.notification.request, what = response.actionIdentifier
        let onlyOpens = asked.identifier == "filed" && what != "back"
        guard !onlyOpens, let one = Purchase(asked.content.userInfo) else { return done() }
        Task { @MainActor in
            await answered(what, one)
            done()
        }
    }
    /// With ynai up it comes down from the top all the same: it was asked for.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler show: @escaping (UNNotificationPresentationOptions) -> Void) {
        show([.banner, .list, .sound])
    }
}

/// A purchase as the page says it, and as its notification carries it.
struct Purchase: Sendable {
    let id: String, payee: String, amount: String, looks: String, other: String?

    init?(_ said: Any?) {
        guard let said = said as? [AnyHashable: Any], let id = said["id"] as? String, let payee = said["payee"] as? String,
              let amount = said["amount"] as? String, let looks = said["looks"] as? String else { return nil }
        (self.id, self.payee, self.amount, self.looks) = (id, payee, amount, looks)
        other = said["other"] as? String
    }
    var said: [String: String] {
        var said = ["id": id, "payee": payee, "amount": amount, "looks": looks]
        said["other"] = other
        return said
    }
    /// iOS shows four at most. The two that file it ask for his face first, so nobody else can from a phone left on a table.
    var answers: [UNNotificationAction] {
        [UNNotificationAction(identifier: "looks", title: "File in \(looks)", options: .authenticationRequired, icon: UNNotificationActionIcon(systemImageName: "checkmark"))]
            + (other.map { [UNNotificationAction(identifier: "other", title: $0, options: .authenticationRequired)] } ?? [])
            + [UNNotificationAction(identifier: "another", title: "Pick another", options: .foreground), UNNotificationAction(identifier: "later", title: "Later", options: [])]
    }
}
