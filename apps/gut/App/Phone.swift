import UIKit
import WebKit

/// Sends the site what the phone knows, by itself: a few numbers a day from Apple Health (HealthDays.swift) and each place its owner
/// stopped (Stops.swift). It goes to the site's own door with the sign-in the page left in this app, so there's no key here, and
/// with the sign-in run out nothing is lost: it waits for the next one.
///
/// iOS wakes the app for a stop, for having moved, and at most once an hour for something new in Health. It also goes when the app
/// is opened. A send may be repeated, or come twice: the site keeps one of each.
@MainActor final class Phone: Feature {
    private let health = HealthDays()
    private lazy var stops = Stops { [weak self] in await self?.send() } changed: { [weak self] in await self?.tell() }
    private var going = false, again = false, hurry = false
    private var time = UIBackgroundTaskIdentifier.invalid

    /// iOS starts the app for these with no screen, so they're set going here and not by the page.
    func start() {
        stops.start()
        if Kept.now.askedHealth { watchHealth() }
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            // Back from Settings, maybe with another answer.
            Task { @MainActor in await self?.tell(); await self?.send() }
        }
    }

    func hear(_ message: [String: Any]) {
        guard let what = message["phone"] as? String else { return }
        Task {
            switch what {
            case "send":
                guard let ask = try? JSONDecoder().decode(Ask.self, from: JSONSerialization.data(withJSONObject: message)) else { return }
                if ask != Kept.now.ask { Kept.change { $0.ask = ask; $0.healthThrough = nil } }
                if await health.standing(ask) == "asked" { watchHealth() }
                await tell()
                await send(hurry: true)
            case "state": await tell()
            case "health":
                guard let ask = Kept.now.ask, await health.askFor(ask) else { return await tell() }
                Kept.change { $0.healthThrough = nil }         // what he has just allowed brings its own past too
                watchHealth()
                await tell()
                await send(hurry: true)
            case "places": stops.ask()
            case "settings":
                if let page = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(page) }
            default: break
            }
        }
    }

    private func watchHealth() {
        guard let ask = Kept.now.ask else { return }
        Kept.change { $0.askedHealth = true }
        health.watch(ask) { [weak self] in await self?.send() }
    }

    /// Nothing till the page has said what to read: an app that can't do its half yet shows as no app at all.
    private func tell() async {
        guard let ask = Kept.now.ask else { return }
        Page.tell("phone", ["health": await health.standing(ask), "places": stops.standing])
    }

    // MARK: Sending

    private func send(hurry: Bool = false) async {
        self.hurry = self.hurry || hurry
        if going { again = true; return }
        going = true
        // Woken in the background, the app gets a few seconds; this asks for up to thirty.
        time = UIApplication.shared.beginBackgroundTask { [weak self] in self?.timeIsUp() }
        repeat { again = false; await sendOnce() } while again
        timeIsUp()
        going = false
    }
    private func timeIsUp() {
        if time != .invalid { UIApplication.shared.endBackgroundTask(time) }
        time = .invalid
    }

    private func sendOnce() async {
        // New stops go at once. Health and an empty "still here" can wait half an hour, or iOS stops waking the app so readily.
        guard hurry || !Kept.now.stops.isEmpty || Date.now.timeIntervalSince(Kept.now.landed ?? .distantPast) > 30 * 60 else { return }
        hurry = false
        await stops.nameThem()
        let going = Array(Kept.now.stops.prefix(400))         // the site takes 500 at a time
        var sheet = Sheet()
        if !going.isEmpty || stops.well { sheet.location = .init(visits: going) }
        if let ask = Kept.now.ask, Kept.now.askedHealth, let days = await health.days(ask, after: Kept.now.healthThrough), !days.isEmpty { sheet.health = .init(days: days) }
        guard sheet.health != nil || sheet.location != nil, await sheet.lands() else { return }
        Kept.change {
            $0.landed = .now
            if sheet.health != nil { $0.healthThrough = .now }
            $0.stops.removeAll(where: going.contains)          // one that ended meanwhile has changed, so it stays and goes again
        }
    }
}

/// What's sent (`phoneSheet` in src/schemas.ts, khglynn/gut). A half that's left out isn't heard from, and the site says so after a while.
private struct Sheet: Encodable {
    struct Health: Encodable { let days: [HealthDays.Day] }
    struct Location: Encodable { let visits: [Stop] }
    var health: Health?, location: Location?

    @MainActor func lands() async -> Bool {
        let host = ".\(App.site.host() ?? "")"
        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies().filter { host.hasSuffix($0.domain.hasPrefix(".") ? $0.domain : ".\($0.domain)") }
        let json = JSONEncoder()
        json.dateEncodingStrategy = .iso8601
        guard !cookies.isEmpty, let body = try? json.encode(self) else { return false }

        var request = URLRequest(url: App.site.appending(path: "api/import/phone"), timeoutInterval: 20)
        request.httpMethod = "POST"
        request.httpBody = body
        request.allHTTPHeaderFields = HTTPCookie.requestHeaderFields(with: cookies)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(App.userAgent, forHTTPHeaderField: "User-Agent")
        let settings = URLSessionConfiguration.ephemeral
        settings.httpShouldSetCookies = false                  // the ones above, and nothing kept
        let session = URLSession(configuration: settings, delegate: NoDetour(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        // Signed out, the door answers with its own page, or the way to it. Only the site's own yes counts.
        guard let (_, said) = try? await session.data(for: request), let answer = said as? HTTPURLResponse else { return false }
        return (200..<300).contains(answer.statusCode) && answer.mimeType == "application/json"
    }

    private final class NoDetour: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler go: @escaping (URLRequest?) -> Void) { go(nil) }
    }
}

/// What has to outlast the app being closed, in one small file on this phone. Readable once the phone has been unlocked since it
/// was last started, because iOS wakes the app with the phone locked.
struct Kept: Codable {
    var ask: Ask?
    /// iOS has shown him Health's own sheet.
    var askedHealth = false
    /// Everything in Health up to then is at the site.
    var healthThrough: Date?
    /// The last time anything reached the site.
    var landed: Date?
    /// Stops the site hasn't got, or has only the start of.
    var stops: [Stop] = []
    /// The last stop's spot (till there's one, the first iOS gave), and the first and last time since that he was miles from it with no other stop to show for it.
    var at: [Double]?, away: [Date] = []

    @MainActor static private(set) var now: Kept = read() ?? Kept()
    /// The file is there and can't be read: the phone hasn't been unlocked since it was started. Writing then would lose what's in it.
    @MainActor private static var shut = false
    @MainActor private static func read() -> Kept? {
        shut = false
        guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else { return nil }
        guard let data = try? Data(contentsOf: file) else { shut = true; return nil }
        return try? JSONDecoder().decode(Kept.self, from: data)
    }
    @MainActor static func change(_ how: (inout Kept) -> Void) {
        if shut, var was = read() { was.stops += now.stops; now = was }
        how(&now)
        guard !shut else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(now).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    private static let file = URL.applicationSupportDirectory.appending(path: "phone.json")
}
