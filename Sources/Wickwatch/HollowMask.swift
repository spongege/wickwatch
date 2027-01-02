import SwiftUI

/// A bone-white Hollow mask with converging cheek slashes, a pointed chin and amber eyes.
enum HollowMask {
    private static let face = Path { p in
        p.move(to: CGPoint(x: 55, y: 9))
        p.addQuadCurve(to: CGPoint(x: 87, y: 15), control: CGPoint(x: 72, y: 7))
        p.addQuadCurve(to: CGPoint(x: 99, y: 46), control: CGPoint(x: 97, y: 27))
        p.addQuadCurve(to: CGPoint(x: 91, y: 72), control: CGPoint(x: 100, y: 62))
        p.addLine(to: CGPoint(x: 84, y: 76))
        p.addLine(to: CGPoint(x: 81, y: 91))
        p.addQuadCurve(to: CGPoint(x: 60, y: 110), control: CGPoint(x: 73, y: 102))
        p.addQuadCurve(to: CGPoint(x: 36, y: 88), control: CGPoint(x: 46, y: 103))
        p.addLine(to: CGPoint(x: 34, y: 75))
        p.addLine(to: CGPoint(x: 26, y: 69))
        p.addQuadCurve(to: CGPoint(x: 23, y: 36), control: CGPoint(x: 17, y: 50))
        p.addQuadCurve(to: CGPoint(x: 55, y: 9), control: CGPoint(x: 29, y: 16))
        p.closeSubpath()
    }

    private static let eye = Path { p in
        p.move(to: CGPoint(x: 27, y: 42))
        p.addQuadCurve(to: CGPoint(x: 55, y: 56), control: CGPoint(x: 47, y: 46))
        p.addQuadCurve(to: CGPoint(x: 32, y: 57), control: CGPoint(x: 43, y: 64))
        p.addQuadCurve(to: CGPoint(x: 27, y: 42), control: CGPoint(x: 29, y: 51))
        p.closeSubpath()
    }

    static func draw(in c: GraphicsContext) {
        let black = ink(0x211F29)
        c.fill(face, with: .linearGradient(Gradient(colors: [ink(0xFFF9E9), ink(0xECE6D9), ink(0xABAAB0)]),
                                           startPoint: CGPoint(x: 37, y: 27), endPoint: CGPoint(x: 94, y: 84)))
        c.stroke(face, with: .color(black), lineWidth: 3)
        var painted = c
        painted.clip(to: face)
        var stripes = Path()
        stripes.addLines([CGPoint(x: 44, y: 6), CGPoint(x: 56, y: 8), CGPoint(x: 65, y: 43),
                          CGPoint(x: 59, y: 51), CGPoint(x: 52, y: 30)])
        stripes.closeSubpath()
        stripes.move(to: CGPoint(x: 81, y: 7))
        stripes.addQuadCurve(to: CGPoint(x: 68, y: 41), control: CGPoint(x: 80, y: 31))
        stripes.addQuadCurve(to: CGPoint(x: 96, y: 17), control: CGPoint(x: 89, y: 33))
        stripes.closeSubpath()
        stripes.move(to: CGPoint(x: 100, y: 54))
        stripes.addQuadCurve(to: CGPoint(x: 65, y: 89), control: CGPoint(x: 85, y: 75))
        stripes.addQuadCurve(to: CGPoint(x: 99, y: 65), control: CGPoint(x: 86, y: 83))
        stripes.closeSubpath()
        painted.fill(stripes, with: .color(ink(0xB93932)))
        for isRight in [false, true] {
            var side = c
            if isRight {
                side.translateBy(x: 120, y: 0)
                side.scaleBy(x: -1, y: 1)
            }
            side.fill(eye, with: .color(black))
            side.fill(Path(ellipseIn: CGRect(x: 42, y: 50, width: 5, height: 6)), with: .color(ink(0xE8A234)))
        }
        var nose = Path()
        nose.addLines([CGPoint(x: 59, y: 61), CGPoint(x: 54, y: 73),
                       CGPoint(x: 61, y: 69), CGPoint(x: 66, y: 73)])
        nose.closeSubpath()
        c.fill(nose, with: .color(black))
        var jaw = Path()
        jaw.move(to: CGPoint(x: 41, y: 77))
        jaw.addQuadCurve(to: CGPoint(x: 79, y: 76), control: CGPoint(x: 58, y: 91))
        for x in stride(from: 44, through: 76, by: 8) {
            let offset = 1 - abs(CGFloat(x - 60)) / 20
            let y = 78 + 6 * offset
            jaw.move(to: CGPoint(x: CGFloat(x), y: y - 3))
            jaw.addLine(to: CGPoint(x: CGFloat(x) + 1, y: y + 4 + 5 * offset))
        }
        c.stroke(jaw, with: .color(black), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
    }

    static func drawMenuGlyph(in c: CGContext, lit: Bool) {
        c.translateBy(x: 0, y: -0.4)
        c.scaleBy(x: 0.165, y: 0.165)
        c.setLineWidth(7)
        c.addPath(face.cgPath)
        c.drawPath(using: lit ? .fillStroke : .stroke)
        if lit { c.setBlendMode(.clear) }
        c.addPath(eye.cgPath)
        c.fillPath()
        c.saveGState()
        c.translateBy(x: 120, y: 0)
        c.scaleBy(x: -1, y: 1)
        c.addPath(eye.cgPath)
        c.fillPath()
        c.restoreGState()
        c.move(to: CGPoint(x: 53, y: 75))
        c.addLine(to: CGPoint(x: 60, y: 88))
        c.addLine(to: CGPoint(x: 69, y: 74))
        c.strokePath()
    }
}
