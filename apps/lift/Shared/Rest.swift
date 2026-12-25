import ActivityKit
import SwiftUI

/// A workout under way, as Lift's page tells it (site/public/app.js in khglynn/wkt has what each part means).
struct Rest: Codable, Hashable {
    var day: String, name: String, line: String
    /// Milliseconds, as a page has them. `until` is 0 when no rest is running.
    var from: Double, until: Double
    var up: Bool
    var light: String, dark: String

    var began: Date { Date(timeIntervalSince1970: from / 1000) }
    var ends: Date? { until > 0 ? Date(timeIntervalSince1970: until / 1000) : nil }
}
/// The card on the lock screen and in the Dynamic Island. One a workout: each set changes what's on it.
struct RestAttributes: ActivityAttributes { typealias ContentState = Rest }

extension Color {
    /// "#3dff3d"
    init(hex: String) {
        let n = Int(hex.dropFirst(), radix: 16) ?? 0xffffff
        self.init(red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255)
    }
}
