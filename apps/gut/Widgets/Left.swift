import SwiftUI
import WidgetKit

/// What's left of today, and whether the last meal sat well, as Gut's page works it out. This only draws it:
///
///     {pictures: {blau, rosie, segi, gordo, pylo}}      whoever stands for calories, protein, carbs, fat, and a meal. They're his, so none are in this repo
///     {glance: {days: [{from, lead: {n, words, at, end}, macros: [{n, word, at, end}], ask: {title, good, okay, rough}}]}}
///
/// `days` is a list of what's true and from when, in ms: now, then "how did it sit?" once a meal has had time to, then a new day with nothing
/// in it. `at` is how far along its track somebody is, and `end`, when there is one, where the day's number was: past that is over. `ask` has
/// the part of the page each answer opens, which writes it down.
private struct Facts: Codable { var days: [Day] }
private struct Day: Codable {
    struct Lead: Codable { var n: String, words: String, at: Double, end: Double? }
    struct Macro: Codable { var n: String, word: String, at: Double, end: Double? }
    struct Ask: Codable { var title: String, good: String, okay: String, rough: String }
    var from: Double, lead: Lead, macros: [Macro], ask: Ask?
}

@main struct LeftToday: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "left", provider: Days()) { Face(day: $0.day) }
            .configurationDisplayName("What’s left")
            .description("Calories and macros left today, and how a meal sat.")
            .supportedFamilies([.systemMedium, .systemSmall, .accessoryRectangular, .accessoryCircular])
            .contentMarginsDisabled()
    }
}

private struct Moment: TimelineEntry { let date: Date, day: Day? }
private struct Days: TimelineProvider {
    private var known: [Moment] {
        let days = (Glance.read(Facts.self)?.days ?? []).sorted { $0.from < $1.from }.map { Moment(date: Date(timeIntervalSince1970: $0.from / 1000), day: $0) }, now = Date.now
        return [Moment(date: now, day: days.last { $0.date <= now }?.day)] + days.filter { $0.date > now }
    }
    func placeholder(in context: Context) -> Moment { Moment(date: .now, day: nil) }
    func getSnapshot(in context: Context, completion: @escaping (Moment) -> Void) { completion(known[0]) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Moment>) -> Void) { completion(Timeline(entries: known, policy: .never)) }
}

private extension Color { static let ink = Color(hex: "#1b1524"), paper = Color(hex: "#e9f3d2"), card = Color(hex: "#f7fbeb"), lime = Color(hex: "#9bd32b"), pink = Color(hex: "#ff48b0") }
private extension Font {
    static func wide(_ size: CGFloat) -> Font { .custom("ArchivoGut-Wide", fixedSize: size) }
    static func loud(_ size: CGFloat) -> Font { .custom("ArchivoGut-Loud", fixedSize: size) }
    static func plain(_ size: CGFloat) -> Font { .custom("ArchivoGut-Plain", fixedSize: size) }
}
private func gut(_ part: String) -> URL { URL(string: "https://gut.kevinhg.com/#" + part) ?? URL(string: "https://gut.kevinhg.com/")! }

private struct Face: View {
    @Environment(\.widgetFamily) private var family
    let day: Day?
    var body: some View {
        Group {
            switch (family, day) {
            case (.accessoryRectangular, _): Locked(day: day)
            case (.accessoryCircular, _): Round(day: day)
            case (.systemMedium, let day?): if let ask = day.ask { Sat(ask: ask) } else { Wide(day: day) }
            case (_, let day?): Square(day: day)
            default: Text("Open Gut, and what’s left today shows up here.").font(.loud(15)).foregroundStyle(Color.ink).multilineTextAlignment(.center).padding(16)
            }
        }
        .widgetURL(gut("/food/day"))
        .containerBackground(for: .widget) { family == .systemMedium && day?.ask != nil ? Color.pink : Color.paper }
    }
}

/// A track with somebody walking it. Past where the day's number was is over: striped, after a line.
private struct Track: View {
    let who: String, size: CGFloat, at: Double, end: Double?, thick: CGFloat
    /// How much of the picture is below their feet.
    var feet: CGFloat = 0.24

    var body: some View {
        GeometryReader { box in
            let wide = box.size.width, along = min(max(at, 0), 1) * wide, line = end.map { min(max($0, 0), 1) * wide }
            ZStack(alignment: .bottomLeading) {
                Glance.picture(who)?.resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit().frame(width: size)
                    .offset(x: max(-size * 0.14, min(wide - size * 0.84, along - size * 0.74)), y: size * feet + 1 - thick)
                ZStack(alignment: .leading) {
                    Color.card
                    Color.lime.frame(width: min(along, line ?? along))
                    if let line { Stripes().stroke(Color.ink, lineWidth: 1.5).background(Color.lime).frame(width: max(0, along - line)).clipped().offset(x: line) }
                    Color.ink.frame(width: 2).offset(x: (line ?? along) - 2).opacity(at > 0 ? 1 : 0)
                }
                .frame(height: thick)
                .clipShape(.capsule)
                .overlay { Capsule().strokeBorder(Color.ink, lineWidth: 2) }
            }
            .frame(height: box.size.height, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}
private struct Stripes: Shape {
    func path(in box: CGRect) -> Path {
        Path { path in for x in stride(from: box.minX - box.height, to: box.maxX, by: 8.5) { path.move(to: CGPoint(x: x, y: box.maxY)); path.addLine(to: CGPoint(x: x + box.height, y: box.minY)) } }
    }
}

/// "350 cal left", or only words when there's no number to say.
private struct Lead: View {
    let lead: Day.Lead, big: CGFloat, small: CGFloat
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if !lead.n.isEmpty { Text(lead.n).font(.wide(big)).layoutPriority(1) }
            Text(lead.words).font(lead.n.isEmpty ? .loud(big * 0.62) : .loud(small))
        }
        .foregroundStyle(Color.ink)
        .lineLimit(1).minimumScaleFactor(0.6)
        .privacySensitive()
    }
}

private struct Wide: View {
    let day: Day
    private let cast = [("rosie", 54.0), ("segi", 54), ("gordo", 50)]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Track(who: "blau", size: 96, at: day.lead.at, end: day.lead.end, thick: 18).frame(height: 54)
            Lead(lead: day.lead, big: 33, small: 16).frame(height: 34).padding(.leading, 2)
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                ForEach(Array(day.macros.prefix(3).enumerated()), id: \.offset) { i, macro in
                    VStack(alignment: .leading, spacing: 4) {
                        Track(who: cast[i].0, size: cast[i].1, at: macro.at, end: macro.end, thick: 13, feet: 0.2).frame(height: 36)
                        HStack(alignment: .firstTextBaseline, spacing: 4) { Text(macro.n).font(.wide(20)).layoutPriority(1); Text("g " + macro.word).font(.loud(13)) }
                            .foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.6).privacySensitive()
                    }
                }
            }
        }
        .padding(EdgeInsets(top: 9, leading: 14, bottom: 11, trailing: 14))
    }
}

private struct Square: View {
    let day: Day
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Track(who: "blau", size: 84, at: day.lead.at, end: day.lead.end, thick: 18).frame(height: 50)
            Lead(lead: day.lead, big: 34, small: 13).frame(height: 40)
            Spacer(minLength: 0)
            Color(hex: "#bfd193").frame(height: 2)
            HStack(alignment: .top, spacing: 4) {
                ForEach(Array(day.macros.prefix(3).enumerated()), id: \.offset) { _, macro in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(macro.n).font(.wide(16)).foregroundStyle(Color.ink)
                        Text(macro.word).font(.plain(11.5)).foregroundStyle(Color(hex: "#473f58"))
                    }
                    .lineLimit(1).minimumScaleFactor(0.6).privacySensitive()
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.top, 7)
        }
        .padding(EdgeInsets(top: 9, leading: 15, bottom: 13, trailing: 15))
    }
}

/// Once a meal has had time to: one tap, and the page writes it down.
private struct Sat: View {
    let ask: Day.Ask
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Glance.picture("pylo")?.resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit().frame(width: 168).offset(x: 14, y: -26).accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text(ask.title).font(.loud(21)).foregroundStyle(Color.ink).lineLimit(3).minimumScaleFactor(0.7).frame(maxWidth: 220, alignment: .leading).privacySensitive()
                Spacer(minLength: 4)
                HStack(spacing: 11) {
                    Answer(word: "Good", mouth: 1, part: ask.good); Answer(word: "Okay", mouth: 0, part: ask.okay); Answer(word: "Rough", mouth: -1, part: ask.rough)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 14, leading: 14, bottom: 16, trailing: 17))
        }
    }
}
private struct Answer: View {
    let word: String, mouth: CGFloat, part: String
    var body: some View {
        Link(destination: gut(part)) {
            VStack(spacing: 3) {
                Path { p in
                    p.addEllipse(in: CGRect(x: 2, y: 2, width: 22, height: 22))
                    for x in [9.5, 16.5] { p.move(to: CGPoint(x: x, y: 9.5)); p.addLine(to: CGPoint(x: x, y: 11.5)) }
                    p.move(to: CGPoint(x: 9, y: 16.5 - mouth))
                    p.addQuadCurve(to: CGPoint(x: 17, y: 16.5 - mouth), control: CGPoint(x: 13, y: 16.5 + mouth * 3.5))
                }
                .stroke(Color.ink, style: StrokeStyle(lineWidth: 2.2, lineCap: .round)).frame(width: 26, height: 26)
                Text(word).font(.loud(13)).foregroundStyle(Color.ink)
            }
            .frame(maxWidth: .infinity).frame(height: 62)
            .background(Color.card, in: .rect(cornerRadius: 14)).overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.ink, lineWidth: 2) }
            .background(Color.ink, in: RoundedRectangle(cornerRadius: 14).offset(x: 3, y: 4))
        }
    }
}

// ---- On the lock screen, where iOS takes the colour out. The numbers wait for Face ID (Widgets.entitlements) ----

private struct Locked: View {
    let day: Day?
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let day {
                HStack(alignment: .firstTextBaseline, spacing: 5) { if !day.lead.n.isEmpty { Text(day.lead.n).font(.wide(22)) }; Text(day.lead.words).font(.loud(15)) }
                ProgressView(value: min(max(day.lead.at, 0), 1)).progressViewStyle(.linear).scaleEffect(y: 1.8)
                HStack(spacing: 9) { ForEach(Array(day.macros.prefix(3).enumerated()), id: \.offset) { _, macro in Text("\(Text(macro.n).font(.wide(12.5))) \(String(macro.word.prefix(4)))").font(.plain(12.5)) } }
            } else {
                Text("Gut").font(.wide(20)); Text("Open it to see what’s left").font(.plain(13))
            }
        }
        .lineLimit(1).minimumScaleFactor(0.6).privacySensitive()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
private struct Round: View {
    let day: Day?
    var body: some View {
        Gauge(value: min(max(day?.lead.at ?? 0, 0), 1)) { Text("cal") } currentValueLabel: {
            VStack(spacing: -1) { Text(day?.lead.n ?? "Gut").font(.wide(15)); if let word = day?.lead.words.split(separator: " ").last { Text(word).font(.plain(10)) } }.minimumScaleFactor(0.5)
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .privacySensitive()
    }
}
