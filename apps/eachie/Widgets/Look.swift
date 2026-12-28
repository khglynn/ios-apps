import SwiftUI
import WidgetKit

@main struct EveryWidget: WidgetBundle {
    var body: some Widget { AskWidget(); RoundActivity() }
}

extension Color { static let silk = Color(hex: "#EEF3FF"), night = Color(hex: "#06142A"), mist = Color(hex: "#C9D4EA") }
extension Font {
    static func serif(_ size: CGFloat) -> Font { .custom("InstrumentSerif-Italic", fixedSize: size) }
    static func sans(_ size: CGFloat, bold: Bool = false) -> Font { .custom(bold ? "InstrumentSans-Bold" : "InstrumentSans-Medium", fixedSize: size) }
}

/// Where a tap goes: a part of her page, which knows these (iphone/main.tsx in khglynn/eachie). One that doesn't yet opens at the question box.
enum Way {
    static let say = URL(string: "https://eachie.ai/iphone#say")!, type = URL(string: "https://eachie.ai/iphone#type")!
    static func round(_ id: String) -> URL { URL(string: "https://eachie.ai/iphone#round/\(id)") ?? say }
}

/// Who agrees, by shape and not by colour, as her page draws it small (`Split` in iphone/web.tsx): threads only join two neighbours that
/// agree, one that differs is short and dashed, and one that hasn't answered is dots.
struct Split: View {
    let who: [String]
    /// For the Dynamic Island, where it's as small as a letter.
    var heavy = false, ground = Color.night

    var body: some View {
        Canvas { ink, size in
            let k = Double(min(size.width, size.height)) / 212, count = who.count, thick = heavy ? 2.5 : 1.0
            guard count > 2 else { return }
            func at(_ i: Double, _ r: Double) -> CGPoint {
                let turn = (-112.5 + i * 360 / Double(count)) * .pi / 180
                return CGPoint(x: (106 + cos(turn) * r) * k, y: (106 + sin(turn) * r) * k)
            }
            func line(_ width: Double, _ dash: [Double] = []) -> StrokeStyle { StrokeStyle(lineWidth: CGFloat(width * thick * k), lineCap: .round, dash: dash.map { CGFloat($0 * (heavy ? 1.6 : 1) * k) }) }
            func dot(_ i: Int, _ r: Double, _ size: Double) -> Path { let p = at(Double(i), r); return Path(ellipseIn: CGRect(x: p.x - size * k, y: p.y - size * k, width: size * 2 * k, height: size * 2 * k)) }
            let tip = who.map { $0 == "no" ? 60.0 : $0 == "yes" || $0 == "in" ? 97 : 70 }
            for i in 0..<count {
                let j = (i + 1) % count
                guard who[i] == "yes", who[j] == "yes" else { continue }
                for part in [0.42, 0.7, 0.95] {
                    var thread = Path()
                    thread.move(to: at(Double(i), tip[i] * part))
                    thread.addQuadCurve(to: at(Double(i) + 1, tip[j] * part), control: at(Double(i) + 0.5, (tip[i] + tip[j]) / 2 * part * 0.8))
                    ink.stroke(thread, with: .color(.silk.opacity(0.75)), style: line(heavy ? 2.6 : 3.6))
                }
            }
            for (i, side) in who.enumerated() {
                let solid = side == "yes" || side == "in"
                var strand = Path()
                strand.move(to: at(Double(i), 13))
                strand.addLine(to: at(Double(i), side == "no" ? tip[i] - 4 : tip[i]))
                ink.stroke(strand, with: .color(.silk.opacity(solid || side == "no" ? 1 : 0.7)), style: line(solid || side == "no" ? 3.4 : 2.4, solid ? [] : side == "no" ? [8, 7] : [1.5, 9]))
                if solid { ink.fill(dot(i, tip[i], heavy ? 9 : 4.6), with: .color(.silk)) }
                if side == "no" { let end = dot(i, tip[i], heavy ? 10 : 6.4); ink.fill(end, with: .color(ground)); ink.stroke(end, with: .color(.silk), style: line(3)) }
            }
            let middle = Path(ellipseIn: CGRect(x: 93 * k, y: 93 * k, width: 26 * k, height: 26 * k))
            ink.fill(middle, with: .color(ground))
            ink.stroke(middle, with: .color(.silk.opacity(0.6)), style: line(1.5))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Eachie herself.
struct Spider: View {
    private static let legs: [[Double]] = [
        [84, 90, 66, 84, 52, 72, 49, 55], [80, 98, 64, 88, 42, 91, 34, 114], [80, 108, 62, 107, 52, 126, 51, 146], [84, 116, 67, 128, 70, 149, 81, 164],
        [124, 84, 140, 73, 148, 57, 145, 37], [128, 92, 146, 78, 164, 78, 177, 89], [130, 99, 150, 96, 166, 110, 169, 131], [129, 112, 146, 116, 152, 134, 144, 154],
    ]
    var body: some View {
        Canvas { ink, size in
            let k = Double(size.width) / 166
            func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: (x - 22) * k, y: (y - 26) * k) }
            for leg in Self.legs {
                var path = Path()
                path.move(to: at(leg[0], leg[1]))
                path.addCurve(to: at(leg[6], leg[7]), control1: at(leg[2], leg[3]), control2: at(leg[4], leg[5]))
                ink.stroke(path, with: .foreground, style: StrokeStyle(lineWidth: CGFloat(8.4 * k), lineCap: .round))
            }
            for (x, y, tall) in [(100.5, 68.0, 26.0), (105.0, 106.0, 24.0)] {
                let corner = at(x - 25.5, y - tall)
                ink.fill(Path(ellipseIn: CGRect(x: corner.x, y: corner.y, width: 51 * k, height: tall * 2 * k)), with: .foreground)
            }
        }
        .aspectRatio(166 / 150, contentMode: .fit)
        .accessibilityLabel("Eachie")
    }
}
