import CoreLocation

/// Somewhere he stopped. Either end can be missing: iOS notices some arrivals and leavings late, or not at all.
struct Stop: Codable, Equatable {
    struct Place: Codable, Equatable { var name: String?, street: String?, area: String?, city: String? }
    let arrived: Date?, left: Date?
    let lat: Double, lon: Double
    /// How near the truth that is, in meters.
    let within: Double
    var zone: String
    var place: Place?

    /// iOS tells of one stop twice, on arriving and on leaving, with the same arrival.
    func isSame(as other: Stop) -> Bool { arrived == other.arrived && (arrived != nil || left == other.left) }
}

/// Where he was, as places and times: iOS works out by itself when someone stops somewhere and wakes the app to say so. The way
/// between is never asked for. iOS also wakes it when he has moved a third of a mile or so. That's a chance to send, and where it
/// was isn't kept: only when he was last miles from the last stop, to notice if iOS has quit telling of them.
@MainActor final class Stops: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let heard: () async -> Void, changed: () async -> Void
    private var asking = false

    init(heard: @escaping () async -> Void, changed: @escaping () async -> Void) {
        self.heard = heard
        self.changed = changed
    }

    func start() {
        manager.delegate = self
        listen()
        #if DEBUG
        // The Simulator never stops anywhere. A build someone installs can't be told this.
        if let at = ProcessInfo.processInfo.environment["GUT_STOP"]?.split(separator: ",").compactMap({ Double($0) }), at.count == 2 {
            keep(Stop(arrived: Date(timeIntervalSinceNow: -7200), left: Date(timeIntervalSinceNow: -3600), lat: at[0], lon: at[1], within: 30, zone: TimeZone.current.identifier))
        }
        #endif
    }

    var standing: String {
        switch manager.authorizationStatus {
        case .notDetermined: "unasked"
        case .authorizedAlways: "always"
        case .authorizedWhenInUse: "in_use"
        default: "no"
        }
    }

    /// No news is good news, unless he has been miles away on two days running and iOS hasn't told of one stop. Then it has quit
    /// telling, and the site has to hear nothing to be able to say so.
    var well: Bool {
        guard standing == "always" else { return false }
        guard let first = Kept.now.away.first, let last = Kept.now.away.last else { return true }
        return last.timeIntervalSince(first) < 86_400
    }

    /// iOS asks in two steps: while the app is open, and then the one this needs, always.
    func ask() {
        asking = true
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() } else { step() }
    }
    private func step() {
        if asking, manager.authorizationStatus == .authorizedWhenInUse { manager.requestAlwaysAuthorization() }
        if manager.authorizationStatus != .notDetermined { asking = false }
        listen()
        Task { await changed(); await heard() }
    }
    private func listen() {
        guard manager.authorizationStatus == .authorizedAlways else { return }
        manager.startMonitoringVisits()
        manager.startMonitoringSignificantLocationChanges()
    }

    /// The name Apple's map has for each spot, asked for when there's a signal to ask with.
    func nameThem() async {
        for one in Kept.now.stops where one.place == nil {
            guard let mark = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: one.lat, longitude: one.lon)).first else { return }
            var named = one
            let street = [mark.subThoroughfare, mark.thoroughfare].compactMap { $0 }.joined(separator: " ")
            // For a house the map's name is its address again.
            named.place = .init(name: mark.areasOfInterest?.first ?? (mark.name == street ? nil : mark.name), street: street.isEmpty ? nil : street, area: mark.subLocality, city: mark.locality)
            named.zone = mark.timeZone?.identifier ?? one.zone
            Kept.change { if let i = $0.stops.firstIndex(of: one) { $0.stops[i] = named } }
        }
    }

    private func keep(_ stop: Stop) {
        Kept.change {
            $0.at = [stop.lat, stop.lon]
            $0.away = []
            $0.stops.removeAll { $0.isSame(as: stop) }
            $0.stops = ($0.stops + [stop]).suffix(1000)
        }
        Task { await heard() }
    }

    // MARK: What iOS says, on the main thread, where the manager was made

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { MainActor.assumeIsolated { step() } }

    nonisolated func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {
        let arrived = visit.arrivalDate == .distantPast ? nil : visit.arrivalDate, left = visit.departureDate == .distantFuture ? nil : visit.departureDate
        guard arrived != nil || left != nil else { return }
        let stop = Stop(arrived: arrived, left: left, lat: visit.coordinate.latitude, lon: visit.coordinate.longitude, within: visit.horizontalAccuracy, zone: TimeZone.current.identifier)
        MainActor.assumeIsolated { keep(stop) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations places: [CLLocation]) {
        guard let now = places.last else { return }
        MainActor.assumeIsolated {
            guard let at = Kept.now.at else { return Kept.change { $0.at = [now.coordinate.latitude, now.coordinate.longitude] } }
            if now.horizontalAccuracy >= 0, now.distance(from: CLLocation(latitude: at[0], longitude: at[1])) - now.horizontalAccuracy > 3000 {
                Kept.change { $0.away = [$0.away.first ?? .now, .now] }
            }
            Task { await heard() }
        }
    }
}
