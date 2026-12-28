import SwiftUI
import WidgetKit

@main struct EveryWidget: WidgetBundle {
    var body: some Widget { NextWorkout(); RestCard() }
}

extension Font {
    /// The site's headlines.
    static func poster(_ size: CGFloat) -> Font { .custom("BarlowCondensed-BlackItalic", fixedSize: size) }
    static func barlow(_ size: CGFloat) -> Font { .custom("Barlow-SemiBold", fixedSize: size) }
    /// The liquid metal of Lift's glasses: each letter is a picture, as an emoji's are, so running words can be set in it. This one is
    /// letters and numerals. The other is a clock's numerals and L I F T, with a dark rim that keeps them apart from what's behind. In that
    /// one 0:00 is written LIFT, so a clock that runs out says so by itself, whenever iOS gets round to drawing the card again.
    static func melt(_ size: CGFloat) -> Font { .custom("LiftMelt", fixedSize: size) }
    static func meltClock(_ size: CGFloat) -> Font { .custom("LiftMeltClock", fixedSize: size) }
}

/// A picture the page sent, filling whatever it's put in, or nothing where there isn't one.
struct Sent: View {
    let name: String, alignment: Alignment
    init(_ name: String, alignment: Alignment = .top) { self.name = name; self.alignment = alignment }

    var body: some View {
        Color.clear.overlay(alignment: alignment) {
            if let picture = Glance.picture(name) { picture.resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill() }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}
