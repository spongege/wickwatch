import SwiftUI

/// The blue wing sits behind the silver one. Each wing has three overlapping
/// ranks of flight feathers. Keep the geometry common to the native and web badges.
enum ScoutInsignia {
    private struct Feather: Sendable {
        let base, shoulder, tip, trailing: CGPoint

        init(_ base: (Int, Int), _ shoulder: (Int, Int), _ tip: (Int, Int), _ trailing: (Int, Int)) {
            self.base = CGPoint(x: base.0, y: base.1)
            self.shoulder = CGPoint(x: shoulder.0, y: shoulder.1)
            self.tip = CGPoint(x: tip.0, y: tip.1)
            self.trailing = CGPoint(x: trailing.0, y: trailing.1)
        }

        var leadingControl: CGPoint {
            CGPoint(x: (shoulder.x + tip.x) / 2 - 1, y: (shoulder.y + tip.y) / 2 - 3)
        }

        var trailingControl: CGPoint {
            CGPoint(x: tip.x - 1, y: (tip.y + trailing.y) / 2)
        }
    }

    private static let feathers: [Feather] = [
        // Outer primaries, from the raised tip down to the taper of the shield.
        Feather((72, 31), (71, 21), (91, 1), (87, 14)),
        Feather((74, 42), (75, 31), (98, 16), (93, 28)),
        Feather((76, 54), (77, 43), (99, 32), (94, 44)),
        Feather((76, 66), (78, 55), (99, 46), (94, 56)),
        Feather((75, 77), (77, 67), (98, 62), (91, 71)),
        Feather((72, 87), (76, 78), (96, 75), (88, 82)),
        Feather((68, 97), (73, 89), (91, 88), (84, 93)),
        Feather((63, 106), (69, 99), (85, 99), (78, 104)),
        Feather((59, 114), (64, 108), (78, 108), (71, 113)),
        // The middle row steps across the silver/blue overlap.
        Feather((54, 49), (53, 39), (69, 21), (70, 31)),
        Feather((55, 59), (55, 50), (74, 33), (72, 44)),
        Feather((55, 71), (56, 61), (76, 45), (73, 56)),
        Feather((54, 82), (56, 73), (76, 57), (74, 68)),
        Feather((52, 92), (54, 84), (74, 70), (71, 80)),
        Feather((49, 101), (52, 94), (71, 82), (67, 91)),
        Feather((46, 110), (50, 103), (66, 93), (62, 101)),
        Feather((42, 118), (46, 112), (61, 104), (57, 111)),
        // Inner coverts narrow into the crossed quills below the shield.
        Feather((38, 66), (39, 55), (52, 41), (51, 51)),
        Feather((37, 77), (38, 68), (53, 53), (52, 63)),
        Feather((37, 87), (38, 79), (54, 65), (52, 74)),
        Feather((36, 96), (37, 89), (53, 76), (51, 84)),
        Feather((35, 105), (36, 98), (51, 86), (49, 94)),
        Feather((32, 114), (34, 107), (49, 96), (46, 103)),
        Feather((27, 123), (31, 116), (45, 106), (41, 113)),
        Feather((19, 132), (26, 125), (41, 116), (36, 122)),
    ]

    private static let wing = Path { path in
        for f in feathers {
            path.move(to: f.base)
            path.addLine(to: f.shoulder)
            path.addQuadCurve(to: f.tip, control: f.leadingControl)
            path.addQuadCurve(to: f.trailing, control: f.trailingControl)
            path.closeSubpath()
        }
    }

    static let webWingPath: String = {
        func point(_ p: CGPoint) -> String {
            "\(Int(p.x.rounded())) \(Int(p.y.rounded()))"
        }
        return feathers.map { f in
            "M\(point(f.base))L\(point(f.shoulder))Q\(point(f.leadingControl)) \(point(f.tip))Q\(point(f.trailingControl)) \(point(f.trailing))Z"
        }.joined()
    }()

    private static let shield = Path { path in
        path.addLines([CGPoint(x: 2, y: 10), CGPoint(x: 98, y: 10), CGPoint(x: 98, y: 104),
                       CGPoint(x: 50, y: 129), CGPoint(x: 2, y: 104)])
        path.closeSubpath()
    }

    static func draw(in context: GraphicsContext, lit: Bool) {
        let charcoal = Color(red: 0.13, green: 0.18, blue: 0.18)
        let chalk = Color(red: 0.90, green: 0.91, blue: 0.85)
        let brass = Color(red: 0.82, green: 0.74, blue: 0.54)
        var c = context
        c.translateBy(x: 19, y: 5)
        c.scaleBy(x: 0.82, y: 0.82)
        c.fill(shield, with: .linearGradient(Gradient(colors: [chalk, Color.gray]),
                                             startPoint: CGPoint(x: 16, y: 10), endPoint: CGPoint(x: 82, y: 120)))
        c.stroke(shield, with: .color(charcoal), lineWidth: 4)
        c.stroke(shield, with: .color(lit ? brass : chalk), lineWidth: 1.6)
        var seam = Path()
        seam.move(to: CGPoint(x: 50, y: 11))
        seam.addLine(to: CGPoint(x: 50, y: 126))
        c.stroke(seam, with: .color(charcoal.opacity(0.65)), lineWidth: 1.3)
        let base = Color(red: 0.12, green: 0.23, blue: 0.39)
        var blueWing = c
        blueWing.translateBy(x: 100, y: 0)
        blueWing.scaleBy(x: -1, y: 1)
        blueWing.fill(wing, with: .linearGradient(Gradient(colors: [base, Color(red: 0.25, green: 0.41, blue: 0.54)]),
                                                  startPoint: .zero, endPoint: CGPoint(x: 75, y: 120)))
        blueWing.stroke(wing, with: .color(charcoal), lineWidth: 1.2)
        c.fill(wing, with: .linearGradient(Gradient(colors: [.white, chalk, Color(red: 0.69, green: 0.75, blue: 0.75)]),
                                           startPoint: CGPoint(x: 85, y: 10), endPoint: CGPoint(x: 40, y: 124)))
        c.stroke(wing, with: .color(charcoal), lineWidth: 1.2)
    }

    /// A separate optical size for the menu bar: three notches and a clear
    /// over/under seam survive at 1x, where individual embroidery would merge.
    static func drawMenuGlyph(in c: CGContext, lit: Bool) {
        let wing = CGMutablePath()
        wing.addLines(between: [CGPoint(x: 6.2, y: 16), CGPoint(x: 8.6, y: 11.1), CGPoint(x: 9.1, y: 7.7),
                                CGPoint(x: 16.3, y: 0.7), CGPoint(x: 15.7, y: 3.9),
                                CGPoint(x: 12.2, y: 7.4), CGPoint(x: 17.4, y: 3.7),
                                CGPoint(x: 16.8, y: 6.5), CGPoint(x: 12, y: 10),
                                CGPoint(x: 16.8, y: 7.9), CGPoint(x: 16, y: 10.2),
                                CGPoint(x: 11, y: 12.6), CGPoint(x: 15, y: 11.4)])
        wing.closeSubpath()
        c.setLineWidth(lit ? 1.6 : 0.85)
        c.addLines(between: [CGPoint(x: 2, y: 2.3), CGPoint(x: 18, y: 2.3), CGPoint(x: 18, y: 13),
                             CGPoint(x: 10, y: 17), CGPoint(x: 2, y: 13)])
        c.closePath()
        c.strokePath()
        c.saveGState()
        c.translateBy(x: 20, y: 0)
        c.scaleBy(x: -1, y: 1)
        c.addPath(wing)
        c.fillPath()
        c.restoreGState()
        c.saveGState()
        c.setBlendMode(.clear)
        c.setLineWidth(1.6)
        c.addPath(wing)
        c.drawPath(using: .fillStroke)
        c.restoreGState()
        c.addPath(wing)
        c.fillPath()
    }
}
