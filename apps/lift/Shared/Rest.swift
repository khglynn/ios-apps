import ActivityKit
import Foundation

/// A workout under way, as Lift's page tells it (site/public/app.js in khglynn/wkt has what each part means): the set that's next, and
/// the rest before it.
struct Rest: Codable, Hashable {
    var day: String, name: String, line: String
    /// Milliseconds, as a page has them. `until` is 0 when no rest is running, or the plan doesn't say how long it is.
    var from: Double, until: Double
    var up: Bool
    var light: String, dark: String
    /// Whose pictures the page has sent for it (rest-asleep, rest-awake and rest-eye). Without it the card is plain. It's in here so
    /// that a card already up is drawn again when its pictures come.
    var art: String?

    var began: Date { Date(timeIntervalSince1970: from / 1000) }
    var ends: Date? { until > 0 ? Date(timeIntervalSince1970: until / 1000) : nil }
}
extension Rest {
    init?(_ said: Any) {
        guard let said = said as? [String: Any], JSONSerialization.isValidJSONObject(said), let data = try? JSONSerialization.data(withJSONObject: said),
              let rest = try? JSONDecoder().decode(Rest.self, from: data) else { return nil }
        self = rest
    }
}

/// The card on the lock screen and in the Dynamic Island. One a workout: each set changes what's on it.
struct RestAttributes: ActivityAttributes { typealias ContentState = Rest }
