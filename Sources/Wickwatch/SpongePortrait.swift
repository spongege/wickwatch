import SwiftUI

/// The porous outline, blue eyes, two teeth and tie remain readable at the 40 pt desktop size.
enum SpongePortrait {
    private static let outline = ink(0x554728)
    private static let body = Path { p in
        p.move(to: CGPoint(x: 20, y: 21))
        p.addQuadCurve(to: CGPoint(x: 41, y: 16), control: CGPoint(x: 20, y: 11))
        p.addQuadCurve(to: CGPoint(x: 58, y: 16), control: CGPoint(x: 49, y: 20))
        p.addQuadCurve(to: CGPoint(x: 76, y: 15), control: CGPoint(x: 66, y: 10))
        p.addQuadCurve(to: CGPoint(x: 98, y: 20), control: CGPoint(x: 98, y: 7))
        p.addQuadCurve(to: CGPoint(x: 100, y: 41), control: CGPoint(x: 95, y: 29))
        p.addQuadCurve(to: CGPoint(x: 98, y: 58), control: CGPoint(x: 104, y: 48))
        p.addQuadCurve(to: CGPoint(x: 99, y: 76), control: CGPoint(x: 95, y: 67))
        p.addQuadCurve(to: CGPoint(x: 93, y: 92), control: CGPoint(x: 103, y: 91))
        p.addQuadCurve(to: CGPoint(x: 28, y: 94), control: CGPoint(x: 60, y: 98))
        p.addQuadCurve(to: CGPoint(x: 22, y: 77), control: CGPoint(x: 18, y: 92))
        p.addQuadCurve(to: CGPoint(x: 20, y: 58), control: CGPoint(x: 24, y: 67))
        p.addQuadCurve(to: CGPoint(x: 20, y: 40), control: CGPoint(x: 15, y: 50))
        p.addQuadCurve(to: CGPoint(x: 20, y: 21), control: CGPoint(x: 23, y: 29))
        p.closeSubpath()
    }

    static func draw(in c: GraphicsContext) {
        c.fill(body, with: .linearGradient(Gradient(colors: [ink(0xFFEB67), ink(0xF6C634)]),
                                           startPoint: CGPoint(x: 47, y: 16), endPoint: CGPoint(x: 65, y: 84)))
        c.stroke(body, with: .color(outline), lineWidth: 2.8)
        let pore = ink(0xBD982E)
        for rect in [CGRect(x: 25, y: 22, width: 8, height: 5), CGRect(x: 87, y: 25, width: 7, height: 4),
                     CGRect(x: 23, y: 49, width: 6, height: 8), CGRect(x: 87, y: 62, width: 8, height: 6),
                     CGRect(x: 28, y: 70, width: 9, height: 5)] {
            c.fill(Path(ellipseIn: rect), with: .color(pore))
        }
        var shirt = c
        shirt.clip(to: body)
        let shirtBand = Path { $0.addRect(CGRect(x: 16, y: 78, width: 88, height: 18)) }
        let trousers = Path { $0.addRect(CGRect(x: 16, y: 88, width: 88, height: 10)) }
        shirt.fill(shirtBand, with: .color(.white))
        shirt.fill(trousers, with: .color(ink(0x96613D)))
        var collar = Path()
        collar.move(to: CGPoint(x: 21, y: 78))
        collar.addLine(to: CGPoint(x: 98, y: 78))
        collar.move(to: CGPoint(x: 43, y: 79))
        collar.addLines([CGPoint(x: 52, y: 87), CGPoint(x: 58, y: 80),
                         CGPoint(x: 69, y: 86), CGPoint(x: 78, y: 78)])
        shirt.stroke(collar, with: .color(outline), lineWidth: 1.4)
        var tie = Path()
        tie.addLines([CGPoint(x: 56, y: 79), CGPoint(x: 65, y: 79), CGPoint(x: 62, y: 84),
                      CGPoint(x: 66, y: 91), CGPoint(x: 60, y: 95), CGPoint(x: 55, y: 90),
                      CGPoint(x: 59, y: 84)])
        tie.closeSubpath()
        shirt.fill(tie, with: .color(ink(0xCC402B)))
        c.stroke(body, with: .color(outline), lineWidth: 2)

        var lashes = Path()
        for x: CGFloat in [46, 72] {
            for slant: CGFloat in [-1, 0, 1] {
                lashes.move(to: CGPoint(x: x + slant * 6, y: 33))
                lashes.addLine(to: CGPoint(x: x + slant * 9, y: 23 + abs(slant) * 2))
            }
        }
        c.stroke(lashes, with: .color(outline), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        for x: CGFloat in [46, 72] {
            let eye = Path(ellipseIn: CGRect(x: x - 13.5, y: 28, width: 27, height: 31))
            c.fill(eye, with: .color(.white))
            c.stroke(eye, with: .color(outline), lineWidth: 1.7)
            let irisX = x < 60 ? x + 2 : x - 2
            c.fill(Path(ellipseIn: CGRect(x: irisX - 6.5, y: 35, width: 13, height: 16)), with: .color(ink(0x64BBD9)))
            c.fill(Path(ellipseIn: CGRect(x: irisX - 3.5, y: 38, width: 7, height: 9)), with: .color(ink(0x243A43)))
            c.fill(Path(ellipseIn: CGRect(x: irisX + 0.4, y: 37, width: 3, height: 3)), with: .color(.white))
        }
        var nose = Path()
        nose.move(to: CGPoint(x: 58, y: 54))
        nose.addQuadCurve(to: CGPoint(x: 68, y: 56), control: CGPoint(x: 70, y: 45))
        nose.addQuadCurve(to: CGPoint(x: 57, y: 59), control: CGPoint(x: 67, y: 62))
        c.fill(nose, with: .color(ink(0xFFDD4E)))
        c.stroke(nose, with: .color(outline), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
        for x: CGFloat in [52, 61] {
            let tooth = Path(roundedRect: CGRect(x: x, y: 65, width: 7, height: 9), cornerRadius: 1.1)
            c.fill(tooth, with: .color(.white))
            c.stroke(tooth, with: .color(outline), lineWidth: 1.3)
        }
        var smile = Path()
        smile.move(to: CGPoint(x: 36, y: 59))
        smile.addQuadCurve(to: CGPoint(x: 83, y: 58), control: CGPoint(x: 58, y: 75))
        c.stroke(smile, with: .color(outline), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
    }

    static func drawMenuGlyph(in c: CGContext, lit: Bool) {
        // A filled or outline sponge, with two eyes and a tie cut on a separate optical grid.
        c.translateBy(x: -1.5, y: -1.3)
        c.scaleBy(x: 0.19, y: 0.19)
        c.setLineWidth(7)
        c.addPath(body.cgPath)
        c.drawPath(using: lit ? .fillStroke : .stroke)
        if lit { c.setBlendMode(.clear) }
        for x: CGFloat in [36, 62] { c.fillEllipse(in: CGRect(x: x, y: 37, width: 15, height: 18)) }
        c.addLines(between: [CGPoint(x: 50, y: 68), CGPoint(x: 69, y: 68),
                             CGPoint(x: 63, y: 86), CGPoint(x: 56, y: 86)])
        c.closePath()
        c.fillPath()
    }
}
