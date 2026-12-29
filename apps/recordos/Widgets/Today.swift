import SwiftUI
import WidgetKit

/// A record a day from the wall. Record OS's page picks them and says three weeks of them each time it's open; this only draws them:
///
///     {pictures: {"cover-3": "data:image/jpeg;base64,…"}}
///     {glance: {days: [{from, id, name, artist, cover, place, among, saved, songs}]}}
///
/// `days` is one record for each day in a row, `from` its midnight in ms. `place` and `among` are its rank: 4 and "8,254", or 3 and
/// "THE 20s". Whatever the page doesn't know is null, and isn't shown.
///
/// Spotify's rules for its records (developer.spotify.com/documentation/design): the cover whole, nothing over it, corners of 4, names as
/// they're written, their full logo beside them at 70 or wider, or the icon at 21 where that won't fit, and a way back to Spotify.
private struct Facts: Codable { var days: [Record] }
private struct Record: Codable {
    var from: Double, id: String, name: String, artist: String, cover: String?, place: Int?, among: String?, saved: Int?, songs: Int?

    /// The page at this record, or with it playing.
    func page(_ what: String) -> URL { URL(string: "https://record-os.kevinhg.com/#\(what)=\(id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")")! }
    var image: Image? { cover.flatMap(Glance.picture) }
}

@main struct TodaysRecord: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "today", provider: Days()) { Face(at: $0.date, record: $0.record) }
            .configurationDisplayName("Today’s record")
            .description("One record from your wall, new each morning.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
            .contentMarginsDisabled()
    }
}

private struct Moment: TimelineEntry { let date: Date, record: Record? }
private struct Days: TimelineProvider {
    private let calendar = Calendar.current
    /// Three weeks after the page was last open they come round again.
    private func record(on date: Date, of days: [Record]) -> Record? {
        guard let first = days.first else { return nil }
        let start = calendar.startOfDay(for: Date(timeIntervalSince1970: first.from / 1000))
        let since = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: date)).day ?? 0
        return days[max(0, since) % days.count]
    }
    /// Now, and the next three midnights. iOS asks again after the last of them.
    private var known: [Moment] {
        let days = (Glance.read(Facts.self)?.days ?? []).sorted { $0.from < $1.from }, now = Date.now
        let nights = (1...3).compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now)) }
        return ([now] + nights).map { Moment(date: $0, record: record(on: $0, of: days)) }
    }
    func placeholder(in context: Context) -> Moment { Moment(date: .now, record: nil) }
    func getSnapshot(in context: Context, completion: @escaping (Moment) -> Void) { completion(known[0]) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Moment>) -> Void) {
        completion(Timeline(entries: known, policy: known[0].record == nil ? .never : .atEnd))
    }
}

private extension Color { static let glow = Color(hex: "#00ff41"), dim = Color(hex: "#4fd873"), panel = Color(hex: "#161916") }
private extension Font { static func terminal(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .monospaced) } }

private struct Face: View {
    @Environment(\.widgetFamily) private var family
    let at: Date, record: Record?
    var body: some View {
        Group {
            if let record {
                switch family {
                case .systemLarge: Whole(at: at, record: record)
                case .systemMedium: Wide(at: at, record: record)
                default: Square(record: record)
                }
            } else {
                Text("// NO RECORD LOADED //\n\nOPEN RECORD OS ONCE").font(.terminal(12, .bold)).multilineTextAlignment(.center).padding(12)
            }
        }
        .foregroundStyle(Color.glow)
        .widgetURL(record?.page("record"))
        .containerBackground(Color.panel, for: .widget)
    }
}

// ---- What they're made of ----

private struct Cover: View {
    let record: Record, side: CGFloat
    var body: some View {
        Group {
            if let image = record.image { image.resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit() }
            else { Color.black.overlay { Text("NO COVER").font(.terminal(11)).foregroundStyle(Color.dim) } }
        }
        .clipShape(.rect(cornerRadius: 4))
        .frame(width: side, height: side)
        .accessibilityLabel(record.image == nil ? "No cover of \(record.name)" : "Cover of \(record.name)")
    }
}
/// "RANK 4 OF 8,254"
private struct Number: View {
    let what: String, n: Int, of: String
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(what).font(.terminal(12)).foregroundStyle(Color.dim)
            Text("\(n)").font(.terminal(38, .bold))
            Text("OF \(of)").font(.terminal(12)).foregroundStyle(Color.dim)
        }
        .lineLimit(1).minimumScaleFactor(0.5)
        .accessibilityElement(children: .combine)
    }
}
private struct Names: View {
    let record: Record, size: CGFloat, lines: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(record.name).font(.terminal(size, .bold)).lineLimit(lines)
            Text(record.artist).font(.terminal(size - 3)).foregroundStyle(Color.dim).lineLimit(1)
        }
        .minimumScaleFactor(0.7)                                  // a long one gets smaller before it's cut
    }
}
private struct Spotify: View { var body: some View { Image("Spotify").resizable().scaledToFit().frame(width: 74).accessibilityLabel("On Spotify") } }
private struct Play: View {
    let record: Record
    var body: some View {
        Link(destination: record.page("play")) {
            Text("PLAY").font(.terminal(14, .bold)).tracking(1).padding(.horizontal, 14).frame(height: 40)
                .background(Color(hex: "#0d3d0d"))
                .overlay { Bevel(lit: true).stroke(Color(hex: "#3e6b3e"), lineWidth: 2); Bevel(lit: false).stroke(Color(hex: "#051205"), lineWidth: 2) }
        }
        .accessibilityLabel("Play \(record.name)")
    }
}
/// Two sides of a raised button: the ones the light is on, or the other two.
private struct Bevel: Shape {
    let lit: Bool
    func path(in box: CGRect) -> Path {
        let one = box.insetBy(dx: 1, dy: 1)
        return Path { path in
            path.move(to: CGPoint(x: lit ? one.minX : one.maxX, y: lit ? one.maxY : one.minY))
            path.addLine(to: CGPoint(x: lit ? one.minX : one.maxX, y: lit ? one.minY : one.maxY))
            path.addLine(to: CGPoint(x: lit ? one.maxX : one.minX, y: lit ? one.minY : one.maxY))
        }
    }
}
private func day(_ date: Date) -> String { "\(date.formatted(.dateTime.weekday(.abbreviated))) \(Calendar.current.component(.day, from: date))".uppercased() }

// ---- The three sizes ----

private struct Whole: View {
    let at: Date, record: Record
    var body: some View {
        GeometryReader { box in
            VStack(spacing: 0) {
                HStack { Text("TODAY’S RECORD"); Spacer(); Text(day(at)) }
                    .font(.terminal(14, .bold)).tracking(1).padding(.horizontal, 20).frame(height: 40)
                    .background(LinearGradient(colors: [Color(hex: "#0a2a0a"), Color(hex: "#0f4a10"), Color(hex: "#0a2a0a")], startPoint: .leading, endPoint: .trailing))
                HStack(alignment: .top, spacing: 14) {
                    let side = min(box.size.width - 32 - 14 - 74, box.size.height - 40 - 14 - 72)
                    Cover(record: record, side: side)
                    VStack(alignment: .leading, spacing: 12) {
                        if let place = record.place, let among = record.among { Number(what: "RANK", n: place, of: among) }
                        if let saved = record.saved, let songs = record.songs { Number(what: "SAVED", n: saved, of: "\(songs)") }
                        Spacer(minLength: 0)
                        Spotify()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).frame(height: side)
                }
                .padding(.horizontal, 16).padding(.top, 14)
                HStack(spacing: 10) { Names(record: record, size: 15, lines: 1); Spacer(minLength: 0); Play(record: record) }
                    .padding(.horizontal, 16).frame(maxHeight: .infinity)
            }
        }
    }
}

private struct Wide: View {
    let at: Date, record: Record
    var body: some View {
        GeometryReader { box in
            HStack(spacing: 14) {
                Cover(record: record, side: box.size.height - 28)
                VStack(alignment: .leading, spacing: 5) {
                    HStack { Text("TODAY’S RECORD"); Spacer(minLength: 4); Text(day(at)) }.font(.terminal(10, .bold)).foregroundStyle(Color.dim).lineLimit(1).minimumScaleFactor(0.8)
                    Names(record: record, size: 15, lines: 2)
                    if let place = record.place, let among = record.among { Text("NO. \(place) OF \(among)").font(.terminal(11)).lineLimit(1).minimumScaleFactor(0.7) }
                    Spacer(minLength: 0)
                    HStack { Spotify(); Spacer(minLength: 0); Play(record: record) }
                }
            }
            .padding(14)
        }
    }
}

/// Also what a phone shows while it charges on its side (StandBy), where iOS makes it bigger and takes the panel away.
private struct Square: View {
    let record: Record
    var body: some View {
        GeometryReader { box in
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
                    Cover(record: record, side: box.size.height - 28 - 38)
                    if let place = record.place {
                        VStack(alignment: .leading, spacing: 0) { Text("NO.").font(.terminal(10)).foregroundStyle(Color.dim); Text("\(place)").font(.terminal(24, .bold)).lineLimit(1).minimumScaleFactor(0.45) }
                    }
                }
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    Names(record: record, size: 13, lines: 1)
                    Spacer(minLength: 0)
                    Image("SpotifyIcon").resizable().scaledToFit().frame(width: 22).accessibilityLabel("On Spotify")
                }
            }
            .padding(14)
        }
    }
}
