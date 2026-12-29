import ActivityKit
import SwiftUI
import WidgetKit

/// The rest between sets: on the lock screen, in the Dynamic Island, and there held open. The workout's own animal sleeps through the
/// rest and wakes from the feet up as it runs out. Then the clock says LIFT.
struct RestCard: Widget {
    /// Back to the set, wherever in Lift they were.
    private let lift = URL(string: "https://lift.kevinhg.com/#lift")

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestAttributes.self) { context in
            Card(clock: Clock(rest: context.state, over: context.isStale))
                .activityBackgroundTint(Color(hex: context.state.dark))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(lift)
        } dynamicIsland: { context in
            let clock = Clock(rest: context.state, over: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) { Opened(clock: clock) }
            } compactLeading: {
                Eye(rest: context.state).padding(.leading, 2)
            } compactTrailing: {
                clock.font(.meltClock(clock.running == nil ? 20 : 22)).multilineTextAlignment(.trailing).frame(width: 56, alignment: .trailing)
            } minimal: {
                Eye(rest: context.state)
            }
            .contentMargins(.all, 0, for: .expanded)
            .keylineTint(Color(hex: context.state.light))
            .widgetURL(lift)
        }
    }
}

/// How long is left, or how long it's been, or that it's time for the set. iOS runs it.
private struct Clock: View {
    let rest: Rest, over: Bool

    /// The time it's running through. Nil: it's time for the set.
    var running: ClosedRange<Date>? {
        if rest.up { return rest.began...rest.began.addingTimeInterval(8 * 3600) }
        guard !over, let ends = rest.ends, ends > rest.began else { return nil }
        return rest.began...ends
    }
    var body: some View {
        if let running { Text(timerInterval: running, countsDown: !rest.up, showsHours: false).lineLimit(1).minimumScaleFactor(0.5) }
        else { Text("LIFT").lineLimit(1).minimumScaleFactor(0.5) }
    }
}

/// The workout's animal, awake. While a rest runs down it's under the one that's asleep, which goes from the feet up as the rest does.
private struct Animal: View {
    let clock: Clock
    private var resting: Bool { clock.running != nil && !clock.rest.up }

    var body: some View {
        Color(hex: clock.rest.dark).overlay {
            if clock.rest.art != nil {
                Sent("rest-awake")
                if resting, let running = clock.running {
                    // Three deep, each a little further down than the last, so where the light has got to has a soft edge.
                    ForEach([(0.4, 18.0), (0.55, 9.0), (1.0, 0.0)], id: \.1) { deep, down in Sent("rest-asleep").opacity(deep).mask { Asleep(running: running).offset(y: down) } }
                }
                // Most of them have a dark middle, for lettering. An owl's face doesn't, so the words bring their own.
                EllipticalGradient(colors: [Color(hex: clock.rest.dark).opacity(0.94), Color(hex: clock.rest.dark).opacity(0)], center: UnitPoint(x: 0.5, y: 0.88), startRadiusFraction: 0.12, endRadiusFraction: 0.6)
            }
        }
    }
}
/// iOS moves a progress bar by itself and nothing else, so this is one hung from the top, as wide as the card, that shrinks as the rest runs
/// out. The part of a bar that's empty can be seen through and isn't quite clear: here that only dims what's awake a little.
private struct Asleep: View {
    let running: ClosedRange<Date>
    var body: some View {
        GeometryReader { box in
            ProgressView(timerInterval: running, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                .progressViewStyle(.linear)
                .tint(.black)
                .frame(width: box.size.height, height: 4)
                .scaleEffect(x: 1.06, y: box.size.width / 3)
                .rotationEffect(.degrees(90))
                .position(x: box.size.width / 2, y: box.size.height / 2)
        }
    }
}

private struct Eye: View {
    let rest: Rest
    var body: some View {
        Group {
            if rest.art != nil { Sent("rest-eye", alignment: .center) }
            else { Text("L").font(.poster(20)).foregroundStyle(Color(hex: rest.light)) }
        }
        .frame(width: 40, height: 29)
        .clipShape(.rect(cornerRadius: 10, style: .continuous))
        .accessibilityLabel("Lift")
    }
}

private struct Card: View {
    let clock: Clock
    private var rest: Rest { clock.rest }

    var body: some View {
        ZStack {
            Animal(clock: clock)
            if clock.running == nil {
                clock.font(.meltClock(108)).frame(maxWidth: .infinity).padding(.horizontal, 16).offset(y: -14)
                VStack {
                    Spacer()
                    HStack(alignment: .firstTextBaseline) {
                        Text(rest.name.uppercased()).font(.poster(21)).foregroundStyle(Color(hex: rest.light)).minimumScaleFactor(0.6)
                        Spacer(minLength: 12)
                        Text(rest.line).font(.barlow(14)).foregroundStyle(.white).minimumScaleFactor(0.7).layoutPriority(1)
                    }
                    .lineLimit(1)
                    .padding(EdgeInsets(top: 26, leading: 20, bottom: 12, trailing: 20))
                    .background(LinearGradient(colors: [.clear, Color(hex: rest.dark)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.6)))
                }
            } else {
                VStack(spacing: 0) {
                    clock.font(.meltClock(84)).multilineTextAlignment(.center).frame(height: 84)
                        .overlay(alignment: .top) { if rest.up { Text("SO\nFAR").font(.poster(15)).lineSpacing(-3).foregroundStyle(.white).offset(x: 132, y: 8) } }
                    Words(rest: rest, size: 23)
                }
                .padding(.top, 14)
            }
        }
        .frame(height: 160)
    }
}

/// Held open, iOS makes it as tall as this and the camera's 37 points, 160 at the most, and then blacks out the last 13, whatever is there.
/// So this is 120, and nothing to read goes in the lowest of it. The animal comes up out of the black and goes back into it.
private struct Opened: View {
    let clock: Clock
    var body: some View {
        ZStack(alignment: .bottom) {
            Animal(clock: clock)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.35), .init(color: .black, location: 0.7), .init(color: .clear, location: 0.91)], startPoint: .top, endPoint: .bottom))
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14), .init(color: .black, location: 0.86), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
            VStack(spacing: 0) {
                clock.font(.meltClock(66)).multilineTextAlignment(.center).frame(maxWidth: .infinity).frame(height: 54)
                Words(rest: clock.rest, size: 20)
            }
            .padding(.bottom, 18)
        }
        .frame(height: 120)
    }
}

private struct Words: View {
    let rest: Rest, size: CGFloat
    var body: some View {
        VStack(spacing: 3) {
            Text(rest.name.uppercased()).font(.poster(size)).foregroundStyle(Color(hex: rest.light)).minimumScaleFactor(0.6)
            Text(rest.line).font(.barlow(14)).foregroundStyle(.white).minimumScaleFactor(0.7)
        }
        .lineLimit(1)
        .padding(.horizontal, 20)
    }
}
