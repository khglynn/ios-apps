import SwiftUI
import WidgetKit

/// What Lift's page says about the workout that's next, and from when: rest today, then ready on Wednesday, is two of these. The page
/// works it out (site/public/glance.js in khglynn/wkt); a widget only shows it.
struct Next: Codable {
    /// Milliseconds, as a page has them.
    var from: Double
    var title: String, line: String
    /// Why this one, on the Home Screen, and in fewer words on the lock screen.
    var why: String, brief: String
    var light: String, dark: String
    /// The part of the page it opens, and whose pictures were sent for it (next-wide, next-square).
    var part: String?, art: String?
}
private struct Facts: Codable { var next: [Next] }

struct NextWorkout: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "next", provider: Days()) { NextFace(next: $0.next) }
            .configurationDisplayName("What’s next")
            .description("Your next workout, and if you’re rested for it.")
            .supportedFamilies([.systemMedium, .systemSmall, .accessoryRectangular])
            .contentMarginsDisabled()
    }
}

private struct Day: TimelineEntry { let date: Date, next: Next? }
private struct Days: TimelineProvider {
    /// What's true now, then each change that's coming. Nothing else moves it: the page says so when a workout is done.
    private var known: [Day] {
        let all = (Glance.read(Facts.self)?.next ?? []).sorted { $0.from < $1.from }, now = Date.now
        let days = all.map { Day(date: Date(timeIntervalSince1970: $0.from / 1000), next: $0) }
        guard let first = days.last(where: { $0.date <= now }) ?? days.first else { return [Day(date: now, next: nil)] }
        return [Day(date: now, next: first.next)] + days.filter { $0.date > now && $0.date != first.date }
    }
    func placeholder(in context: Context) -> Day { Day(date: .now, next: nil) }
    func getSnapshot(in context: Context, completion: @escaping (Day) -> Void) { completion(known[0]) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Day>) -> Void) { completion(Timeline(entries: known, policy: .never)) }
}

private struct NextFace: View {
    @Environment(\.widgetFamily) private var family
    let next: Next?

    var body: some View {
        Group {
            switch (family, next) {
            case (.accessoryRectangular, let next): Locked(next: next)
            case (.systemMedium, let next?): Wide(next: next)
            case (_, let next?): Square(next: next)
            default: Empty()
            }
        }
        .widgetURL(URL(string: "https://lift.kevinhg.com/" + (next?.part.map { "#" + $0 } ?? "")))
        .containerBackground(for: .widget) { Color(hex: next?.dark ?? "#04020c") }
    }
}

private struct Wide: View {
    let next: Next
    var body: some View {
        GeometryReader { box in
            let words = box.size.width * 0.368
            ZStack(alignment: .topLeading) {
                Sent("next-wide", alignment: .center).padding(.leading, words)
                Color(hex: next.dark).frame(width: words)
                Lip(ground: Color(hex: next.dark)).frame(width: 46, height: box.size.height).offset(x: words - 14)
                VStack(alignment: .leading, spacing: 0) {
                    Text(next.title.uppercased()).font(.poster(58)).foregroundStyle(Color(hex: next.light)).lineLimit(1).minimumScaleFactor(0.35).fixedSize(horizontal: false, vertical: true).frame(height: 46)
                    Text(next.line).font(.barlow(14)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.8).padding(.top, 8)
                    Spacer(minLength: 4)
                    Text(next.why).font(.barlow(12.5)).foregroundStyle(Color(hex: "#c9d3e6")).lineLimit(4).minimumScaleFactor(0.75)
                }
                .padding(EdgeInsets(top: 17, leading: 16, bottom: 14, trailing: 2))
                .frame(width: words, alignment: .leading)
            }
        }
    }
}

/// The wall's poster of it, with its name on, as the page printed it.
private struct Square: View {
    let next: Next
    var body: some View {
        ZStack(alignment: .bottom) {
            Sent("next-square", alignment: .center)
            VStack(spacing: 2) {
                if next.art == nil { Text(next.title.uppercased()).font(.poster(44)).foregroundStyle(Color(hex: next.light)).minimumScaleFactor(0.4) }
                Text(next.line).font(.barlow(13.5)).foregroundStyle(.white).minimumScaleFactor(0.75)
            }
            .lineLimit(1)
            .padding(EdgeInsets(top: 14, leading: 10, bottom: 12, trailing: 10))
            .frame(maxWidth: .infinity)
            .background(LinearGradient(colors: [.clear, Color(hex: next.dark)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.5)))
        }
    }
}

/// On the lock screen. iOS takes the colour out of anything there, and the metal stays metal without it.
private struct Locked: View {
    let next: Next?
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(next?.title ?? "Lift").font(.melt(36)).lineLimit(1).minimumScaleFactor(0.45).frame(height: 38, alignment: .leading)
            Text(next?.line ?? "Open it once,").font(.system(size: 13.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
            Text(next?.brief ?? "and what’s next is here").font(.system(size: 13)).opacity(0.8).lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct Empty: View {
    var body: some View {
        VStack(spacing: 6) {
            Text("LIFT").font(.meltClock(52))
            Text("Open it once, and your next workout is here.").font(.barlow(13)).foregroundStyle(.white).multilineTextAlignment(.center)
        }
        .padding(16)
    }
}

/// The bead of chrome between the words and the picture, as the site pours it.
private struct Lip: View {
    let ground: Color
    private struct Edge: Shape {
        var filled = false, by: CGFloat = 0
        func path(in box: CGRect) -> Path {
            let up = box.height / 170
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x + by, y: y * up) }
            return Path { p in
                p.move(to: at(24, -4))
                p.addCurve(to: at(17, 56), control1: at(32, 20), control2: at(14, 34))
                p.addCurve(to: at(33, 102), control1: at(19, 74), control2: at(36, 80))
                p.addCurve(to: at(18, 146), control1: at(31, 120), control2: at(15, 126))
                p.addCurve(to: at(24, 174), control1: at(20, 156), control2: at(26, 162))
                if filled { p.addLine(to: at(0, 174)); p.addLine(to: at(0, -4)); p.closeSubpath() }
            }
        }
    }
    private let chrome = LinearGradient(stops: [
        .init(color: Color(hex: "#04020c"), location: 0), .init(color: Color(hex: "#1d5a3c"), location: 0.3), .init(color: .white, location: 0.48),
        .init(color: Color(hex: "#e8f6ee"), location: 0.6), .init(color: Color(hex: "#28513f"), location: 0.72), .init(color: Color(hex: "#d9ffe9"), location: 0.86), .init(color: .white, location: 1),
    ], startPoint: .leading, endPoint: .trailing)

    var body: some View {
        ZStack {
            Edge(filled: true).fill(ground)
            Edge().stroke(ground, lineWidth: 11)
            Edge().stroke(chrome, lineWidth: 7)
            Edge(by: -1.5).stroke(.white.opacity(0.95), lineWidth: 1.6)
        }
        .accessibilityHidden(true)
    }
}
