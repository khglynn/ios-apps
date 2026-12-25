import ActivityKit
import SwiftUI
import WidgetKit

@main struct RestCard: Widget {
    /// Back to the set, wherever in Lift he was.
    private let lift = URL(string: "https://lift.kevinhg.com/#lift")

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestAttributes.self) { context in
            let clock = Clock(rest: context.state, over: context.isStale)
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Mark(width: 30)
                    Text(context.state.day)
                    Spacer()
                    Text(clock.says)
                }
                .font(.barlow(15))
                Card(clock: clock)
            }
            .foregroundStyle(.white)
            .padding(EdgeInsets(top: 16, leading: 18, bottom: 18, trailing: 18))
            .activityBackgroundTint(Color(hex: context.state.dark))
            .activitySystemActionForegroundColor(.white)
            .widgetURL(lift)
        } dynamicIsland: { context in
            let clock = Clock(rest: context.state, over: context.isStale), light = Color(hex: context.state.light)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Mark(width: 30).foregroundStyle(light).padding(.leading, 6) }
                DynamicIslandExpandedRegion(.trailing) { Text(clock.says).font(.barlow(15)).padding(.trailing, 6) }
                DynamicIslandExpandedRegion(.bottom) { Card(clock: clock).padding(.horizontal, 6) }
            } compactLeading: {
                Mark(width: 28).foregroundStyle(light)
            } compactTrailing: {
                clock.font(.poster(22)).multilineTextAlignment(.trailing).frame(width: 46, alignment: .trailing)
            } minimal: {
                clock.font(.poster(14)).foregroundStyle(light)
            }
            .keylineTint(light)
            .widgetURL(lift)
        }
    }
}

/// How long is left, or how long it's been, or that it's time for the set. iOS runs the clock.
private struct Clock: View {
    let rest: Rest, over: Bool

    private var going: ClosedRange<Date>? {
        if rest.up { return rest.began...rest.began.addingTimeInterval(8 * 3600) }
        guard !over, let ends = rest.ends, ends > rest.began else { return nil }
        return rest.began...ends
    }
    var says: String { rest.up ? "Rested" : going != nil ? "Resting" : rest.ends != nil ? "Rest is over" : "Next set" }
    /// How far through the rest, for a bar that fills by itself. Nil where the plan names no rest.
    var whole: ClosedRange<Date>? { rest.up ? nil : going }

    var body: some View {
        if let going { Text(timerInterval: going, countsDown: !rest.up, showsHours: false).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1) }
        else { Text("GO") }
    }
}

private struct Card: View {
    let clock: Clock
    private var light: Color { Color(hex: clock.rest.light) }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 16) {
                clock.font(.poster(68)).frame(width: 116, height: 58, alignment: .leading)
                VStack(alignment: .leading, spacing: 3) {
                    Text(clock.rest.name.uppercased()).font(.poster(30)).foregroundStyle(light).lineLimit(1).minimumScaleFactor(0.5)
                    Text(clock.rest.line).font(.barlow(16)).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
            }
            if !clock.rest.up {
                Group {
                    if let whole = clock.whole { ProgressView(timerInterval: whole, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() }) }
                    else { ProgressView(value: 1) }
                }
                .tint(light)
                .scaleEffect(y: 2.4)
                .frame(height: 10)
                .accessibilityHidden(true)
            }
        }
    }
}

private struct Mark: View {
    let width: CGFloat
    var body: some View { Image("Mark").resizable().scaledToFit().frame(width: width).accessibilityLabel("Lift") }
}

private extension Font {
    static func poster(_ size: CGFloat) -> Font { .custom("BarlowCondensed-BlackItalic", fixedSize: size) }
    static func barlow(_ size: CGFloat) -> Font { .custom("Barlow-SemiBold", fixedSize: size) }
}
