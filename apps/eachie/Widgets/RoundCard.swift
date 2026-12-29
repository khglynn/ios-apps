import ActivityKit
import SwiftUI
import WidgetKit

/// A question on its way round the eight. Each one that answers joins the web. The words of it are only in the Dynamic Island, open, and the
/// app takes them off that too when the phone locks.
struct RoundActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RoundAttributes.self) { context in
            HStack(spacing: 14) {
                Split(who: context.state.who).frame(width: 110, height: 110)
                Quiet(round: context.state)
            }
            .padding(EdgeInsets(top: 9, leading: 12, bottom: 9, trailing: 16))
            .background { Back(name: "BackCard") { LinearGradient(colors: [.night.opacity(0.3), .night.opacity(0.8)], startPoint: .leading, endPoint: UnitPoint(x: 0.4, y: 0.5)) } }
            .activityBackgroundTint(.night)
            .activitySystemActionForegroundColor(.silk)
            .widgetURL(Way.round(context.state.id))
        } dynamicIsland: { context in
            let round = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 14) {
                        Split(who: round.who, ground: .black).frame(width: 106, height: 106)
                        if round.question.isEmpty { Quiet(round: round) } else { Words(round: round, size: 22) }
                    }
                    .padding(EdgeInsets(top: 0, leading: 16, bottom: 14, trailing: 20))
                    .background { Back(name: "BackCard") { Color.black.opacity(0.35) }.mask(LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.6))) }
                }
            } compactLeading: {
                Split(who: round.who, heavy: true, ground: .black).frame(width: 33, height: 33).padding(.leading, 2)
            } compactTrailing: {
                Text(round.brief).font(.sans(16, bold: true)).foregroundStyle(Color.silk).lineLimit(1).minimumScaleFactor(0.7).padding(.trailing, 2)
            } minimal: {
                Split(who: round.who, heavy: true, ground: .black)
            }
            .contentMargins(.all, 0, for: .expanded)
            .keylineTint(.silk)
            .widgetURL(Way.round(round.id))
        }
    }
}

private struct Quiet: View {
    let round: Round
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(round.line).font(.serif(30)).foregroundStyle(Color.silk).lineLimit(2).minimumScaleFactor(0.7)
            if let under = round.quiet { Text(under).font(.sans(15, bold: true)).foregroundStyle(Color.mist).lineLimit(1).minimumScaleFactor(0.8) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
private struct Words: View {
    let round: Round, size: CGFloat
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(round.question).font(.serif(size)).foregroundStyle(Color.silk).lineLimit(round.lead == nil ? 3 : 2).minimumScaleFactor(0.8)
            Text(round.line).font(.sans(15, bold: true)).foregroundStyle(round.stage == "done" ? Color.silk : Color.mist).lineLimit(1).minimumScaleFactor(0.8)
            if let lead = round.lead, round.stage == "done" { Text(lead).font(.sans(13)).foregroundStyle(Color.mist).lineLimit(2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
