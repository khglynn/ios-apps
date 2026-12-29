import SwiftUI
import WidgetKit

/// The last question that was answered, as her page tells it: `{glance: {last: {id, question, who, said}}}`. `said` is who agrees, in words.
struct Answered: Codable { var id: String, question: String, who: [String], said: String }
private struct Facts: Codable { var last: Answered? }

/// Asking comes first: out loud or typed, in one tap. The last answer is a line under it.
struct AskWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ask", provider: Now()) { AskFace(last: $0.last) }
            .configurationDisplayName("Ask Eachie")
            .description("Ask all eight out loud, or type it.")
            .supportedFamilies([.systemMedium, .systemSmall, .accessoryCircular])
            .contentMarginsDisabled()
    }
}

private struct Moment: TimelineEntry { let date = Date.now, last: Answered? }
private struct Now: TimelineProvider {
    private var moment: Moment { Moment(last: Glance.read(Facts.self)?.last) }
    func placeholder(in context: Context) -> Moment { Moment(last: nil) }
    func getSnapshot(in context: Context, completion: @escaping (Moment) -> Void) { completion(moment) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Moment>) -> Void) { completion(Timeline(entries: [moment], policy: .never)) }
}

private struct AskFace: View {
    @Environment(\.widgetFamily) private var family
    let last: Answered?
    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack { AccessoryWidgetBackground(); Image(systemName: "mic.fill").font(.system(size: 28, weight: .semibold)) }
                .widgetURL(Way.say).accessibilityLabel("Ask Eachie out loud").containerBackground(.clear, for: .widget)
        case .systemMedium:
            Wide(last: last).widgetURL(Way.type).containerBackground(for: .widget) { Back(name: "BackWide") { LinearGradient(colors: [.night.opacity(0.2), .night.opacity(0.7)], startPoint: .leading, endPoint: .trailing) } }
        default:
            Square().widgetURL(Way.say).containerBackground(for: .widget) { Back(name: "BackSmall") { Color.clear } }
        }
    }
}
struct Back<Shade: View>: View {
    let name: String
    @ViewBuilder let shade: Shade
    var body: some View { Color.night.overlay { Image(name).resizable().scaledToFill(); shade }.clipped() }
}

private struct Wide: View {
    let last: Answered?
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Spider().frame(width: 27)
                Text("What do you want to know?").font(.serif(27)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Color.silk)
            Spacer(minLength: 6)
            HStack(spacing: 10) {
                Link(destination: Way.say) {
                    Label("Say it", systemImage: "mic.fill").font(.sans(19, bold: true)).foregroundStyle(Color.night)
                        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.silk, in: .capsule)
                }
                Link(destination: Way.type) {
                    Label("Type", systemImage: "keyboard").font(.sans(17, bold: true)).foregroundStyle(Color.silk)
                        .frame(maxWidth: 112, maxHeight: .infinity).background(Color.silk.opacity(0.14), in: .capsule).overlay { Capsule().strokeBorder(Color.silk.opacity(0.5), lineWidth: 1.5) }
                }
            }
            .frame(height: last == nil ? 74 : 62)
            Spacer(minLength: 6)
            if let last {
                Link(destination: Way.round(last.id)) {
                    HStack(spacing: 8) {
                        Split(who: last.who).frame(width: 28, height: 28).padding(.vertical, -4).padding(.leading, -4)
                        Text(last.said).font(.sans(13.5, bold: true)).foregroundStyle(Color.silk).layoutPriority(1)
                        // A swipe on a locked phone can bring widgets up too. iOS hides this there for somebody who has asked it to.
                        Text(last.question).font(.sans(13.5)).foregroundStyle(Color.mist).privacySensitive()
                        Spacer(minLength: 0)
                    }
                    .lineLimit(1)
                }
            }
        }
        .padding(EdgeInsets(top: 13, leading: 15, bottom: 13, trailing: 15))
    }
}

private struct Square: View {
    var body: some View {
        VStack(alignment: .leading) {
            Spider().frame(width: 26)
            Spacer()
            HStack(alignment: .bottom) {
                Text("Ask all\neight").font(.serif(26)).lineSpacing(-2).fixedSize()
                Spacer(minLength: 4)
                Image(systemName: "mic.fill").font(.system(size: 24, weight: .semibold)).foregroundStyle(Color.night).frame(width: 56, height: 56).background(Color.silk, in: .circle)
            }
        }
        .foregroundStyle(Color.silk)
        .padding(14)
    }
}
