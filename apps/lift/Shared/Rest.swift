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
    /// It takes `name`, `line` and `until` to ring. The others are the card's, so a page that leaves one out costs the card a colour, and
    /// never the buzz.
    init(from said: Decoder) throws {
        let said = try said.container(keyedBy: CodingKeys.self)
        func maybe<Value: Decodable>(_ key: CodingKeys) -> Value? { try? said.decode(Value.self, forKey: key) }
        name = try said.decode(String.self, forKey: .name)
        line = try said.decode(String.self, forKey: .line)
        until = try said.decode(Double.self, forKey: .until)
        day = maybe(.day) ?? ""
        from = maybe(.from) ?? (Date.now.timeIntervalSince1970 * 1000).rounded()
        up = maybe(.up) ?? false
        light = maybe(.light) ?? "#40ff40"
        dark = maybe(.dark) ?? "#0e0014"
        art = maybe(.art)
    }
    init?(_ said: Any) {
        // A page can say what JSON can't (NaN, a date), and one of those would lose all the rest. So each is looked at by itself.
        guard let said = (said as? [String: Any])?.filter({ JSONSerialization.isValidJSONObject([$0.value]) }), let data = try? JSONSerialization.data(withJSONObject: said),
              let rest = try? JSONDecoder().decode(Rest.self, from: data) else { return nil }
        self = rest
    }
}
