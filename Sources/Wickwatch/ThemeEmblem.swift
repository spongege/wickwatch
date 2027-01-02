import SwiftUI

// Full-color artwork uses the lantern's 120 pt coordinate space. The template
// variants omit fine engraving so the outlines stay legible in an 18 pt menu bar.
enum ThemeEmblem {
    private static func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private static let ink = Color(red: 0.11, green: 0.16, blue: 0.19)
    private static let straw = Color(red: 0.91, green: 0.68, blue: 0.31)
    private static let flax = Color(red: 1.00, green: 0.88, blue: 0.58)
    private static let ochre = Color(red: 0.65, green: 0.40, blue: 0.19)
    private static let vermilion = Color(red: 0.81, green: 0.23, blue: 0.16)
    private static let lacquer = Color(red: 0.39, green: 0.11, blue: 0.13)
    private static let silver = Color(red: 0.82, green: 0.87, blue: 0.86)
    private static let pewter = Color(red: 0.45, green: 0.54, blue: 0.56)

    private static let brim = Path { path in
        path.move(to: p(5, 73))
        path.addCurve(to: p(60, 58), control1: p(6, 62), control2: p(34, 58))
        path.addCurve(to: p(115, 72), control1: p(89, 57), control2: p(112, 61))
        path.addCurve(to: p(68, 88), control1: p(116, 81), control2: p(96, 87))
        path.addCurve(to: p(5, 73), control1: p(36, 91), control2: p(8, 85))
        path.closeSubpath()
    }
    private static let crown = Path { path in
        path.move(to: p(28, 68))
        path.addCurve(to: p(50, 32), control1: p(31, 54), control2: p(34, 37))
        path.addCurve(to: p(78, 35), control1: p(61, 28), control2: p(71, 29))
        path.addCurve(to: p(92, 65), control1: p(86, 41), control2: p(89, 52))
        path.addQuadCurve(to: p(28, 68), control: p(66, 80))
        path.closeSubpath()
    }
    private static let ribbon = Path { path in
        path.move(to: p(28, 67))
        path.addQuadCurve(to: p(92, 64), control: p(61, 77))
        path.addLine(to: p(90, 55))
        path.addQuadCurve(to: p(31, 58), control: p(60, 68))
        path.closeSubpath()
    }

    // A single open brushstroke turns from the pointed leaf into its spiral.
    private static let leaf = Path { path in
        path.move(to: p(25, 76))
        path.addQuadCurve(to: p(42, 54), control: p(35, 67))
        path.addCurve(to: p(64, 40), control1: p(48, 43), control2: p(55, 40))
        path.addQuadCurve(to: p(91, 29), control: p(82, 40))
        path.addQuadCurve(to: p(79, 48), control: p(88, 39))
        path.addCurve(to: p(67, 76), control1: p(90, 62), control2: p(80, 75))
        path.addCurve(to: p(45, 65), control1: p(56, 78), control2: p(49, 73))
        path.addCurve(to: p(60, 48), control1: p(41, 56), control2: p(49, 49))
        path.addCurve(to: p(69, 61), control1: p(70, 46), control2: p(76, 55))
        path.addCurve(to: p(57, 59), control1: p(66, 67), control2: p(58, 67))
        path.move(to: p(27, 76))
        path.addQuadCurve(to: p(55, 73), control: p(42, 78))
    }

    static func draw(in context: GraphicsContext, theme: WickwatchTheme, lit: Bool, privacy: Bool) {
        switch theme {
        case .classic: return
        case .spongeBob: SpongePortrait.draw(in: context)
        case .onePiece: drawStrawHat(in: context, lit: lit)
        case .naruto: drawHeadband(in: context, lit: lit)
        case .titan: ScoutInsignia.draw(in: context, lit: lit)
        case .bleach: HollowMask.draw(in: context)
        }
        if lit || privacy { drawStateBadge(in: context, privacy: privacy) }
    }

    private static func drawStrawHat(in context: GraphicsContext, lit: Bool) {
        var c = context
        c.translateBy(x: 60, y: 60)
        c.rotate(by: .degrees(-9))
        c.translateBy(x: -60, y: -60)

        let outline = GraphicsContext.Shading.color(ink)
        c.fill(brim, with: .linearGradient(Gradient(colors: [flax, straw, ochre]),
                                           startPoint: p(39, 59), endPoint: p(65, 90)))
        c.stroke(brim, with: outline, lineWidth: 2.8)
        let weave = Path { path in
            path.move(to: p(10, 73))
            path.addCurve(to: p(110, 73), control1: p(14, 88), control2: p(95, 89))
            path.move(to: p(14, 70))
            path.addCurve(to: p(105, 68), control1: p(23, 83), control2: p(86, 84))
        }
        c.stroke(weave, with: .color(ochre), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [3, 2]))

        c.fill(crown, with: .linearGradient(Gradient(colors: [lit ? .white : flax, straw, ochre]),
                                            startPoint: p(42, 33), endPoint: p(85, 72)))
        c.stroke(crown, with: outline, lineWidth: 2.8)
        var weaveContext = c
        weaveContext.clip(to: crown)
        for level in [35, 41, 47, 53] {
            let y = CGFloat(level)
            let row = Path { path in
                path.move(to: p(30, y))
                path.addQuadCurve(to: p(90, y - 3), control: p(58, y + 12))
            }
            weaveContext.stroke(row, with: .color(ochre.opacity(0.65)),
                                style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [2.5, 2], dashPhase: y / 3))
        }
        c.fill(ribbon, with: .linearGradient(Gradient(colors: [vermilion, lacquer]),
                                             startPoint: p(40, 54), endPoint: p(82, 72)))
        c.stroke(ribbon, with: .color(lacquer), lineWidth: 1)
    }

    private static let sash = Path { path in
        path.move(to: p(13, 41))
        path.addQuadCurve(to: p(96, 38), control: p(56, 31))
        path.addQuadCurve(to: p(113, 35), control: p(105, 40))
        path.addLine(to: p(107, 53))
        path.addQuadCurve(to: p(112, 74), control: p(106, 64))
        path.addLine(to: p(94, 70))
        path.addQuadCurve(to: p(12, 82), control: p(51, 70))
        path.addQuadCurve(to: p(13, 41), control: p(18, 59))
        path.closeSubpath()
    }
    private static let ties = Path { path in
        path.move(to: p(88, 66))
        path.addQuadCurve(to: p(111, 83), control: p(104, 66))
        path.addLine(to: p(100, 85))
        path.addLine(to: p(103, 93))
        path.addQuadCurve(to: p(86, 69), control: p(92, 87))
        path.move(to: p(88, 70))
        path.addQuadCurve(to: p(88, 95), control: p(93, 84))
        path.addLine(to: p(82, 89))
        path.addLine(to: p(76, 92))
        path.addQuadCurve(to: p(83, 69), control: p(81, 79))
        path.closeSubpath()
    }

    private static func drawHeadband(in context: GraphicsContext, lit: Bool) {
        var c = context
        c.translateBy(x: 60, y: 60)
        c.rotate(by: .degrees(-8))
        c.translateBy(x: -60, y: -60)
        c.fill(ties, with: .color(lacquer))
        c.stroke(ties, with: .color(ink), lineWidth: 2)
        c.fill(sash, with: .linearGradient(Gradient(colors: [vermilion, lacquer, ink]),
                                           startPoint: p(46, 35), endPoint: p(54, 77)))
        c.stroke(sash, with: .color(ink), lineWidth: 2)
        let plate = Path(roundedRect: CGRect(x: 18, y: 36, width: 81, height: 39), cornerRadius: 7)
        c.fill(plate, with: .linearGradient(Gradient(colors: [silver, .white, pewter]),
                                            startPoint: p(30, 35), endPoint: p(65, 82)))
        c.stroke(plate, with: .color(ink), lineWidth: 2.4)
        for x: CGFloat in [24, 92] {
            for y: CGFloat in [43, 56, 68] {
                let rivet = Path(ellipseIn: CGRect(x: x - 1.7, y: y - 1.7, width: 3.4, height: 3.4))
                c.fill(rivet, with: .color(ink.opacity(0.85)))
            }
        }
        c.translateBy(x: 20, y: 20)
        c.scaleBy(x: 0.65, y: 0.65)
        c.stroke(leaf, with: .color(lit ? lacquer : ink),
                 style: StrokeStyle(lineWidth: 5.5, lineCap: .round, lineJoin: .round))
    }

    // Color and silhouette both encode state, even on monochrome displays.
    private static func drawStateBadge(in c: GraphicsContext, privacy: Bool) {
        let disc = Path(ellipseIn: CGRect(x: 85, y: 15, width: 23, height: 23))
        c.fill(disc, with: .color(privacy ? Color(red: 0.22, green: 0.29, blue: 0.56) : ink))
        c.stroke(disc, with: .color(privacy ? silver : flax), lineWidth: 1.6)
        let mark = Path { path in
            if privacy {
                path.move(to: p(98, 19))
                path.addCurve(to: p(102, 32), control1: p(89, 21), control2: p(89, 34))
                path.addQuadCurve(to: p(98, 19), control: p(94, 28))
            } else {
                path.move(to: p(96.5, 18.5))
                path.addLine(to: p(98.7, 24))
                path.addLine(to: p(104, 26.5))
                path.addLine(to: p(98.7, 29))
                path.addLine(to: p(96.5, 34.5))
                path.addLine(to: p(94.4, 29))
                path.addLine(to: p(89, 26.5))
                path.addLine(to: p(94.4, 24))
            }
            path.closeSubpath()
        }
        c.fill(mark, with: .color(privacy ? .white : flax))
    }

    static func drawMenuGlyph(in c: CGContext, theme: WickwatchTheme, lit: Bool) {
        c.saveGState()
        defer { c.restoreGState() }
        c.setStrokeColor(gray: 0, alpha: 1)
        c.setFillColor(gray: 0, alpha: 1)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        switch theme {
        case .classic: break
        case .spongeBob: SpongePortrait.drawMenuGlyph(in: c, lit: lit)
        case .onePiece:
            c.translateBy(x: 0.25, y: -1.5)
            c.scaleBy(x: 0.163, y: 0.195)
            c.setLineWidth(8.5)
            c.addPath(brim.cgPath)
            c.strokePath()
            c.addPath(crown.cgPath)
            c.drawPath(using: lit ? .fillStroke : .stroke)
            if lit {
                c.setBlendMode(.clear)
                c.addPath(ribbon.cgPath)
                c.fillPath()
            }
        case .naruto:
            c.translateBy(x: -4.8, y: -4.3)
            c.scaleBy(x: 0.25, y: 0.25)
            c.addPath(leaf.cgPath)
            c.setLineWidth(lit ? 9.5 : 6.5)
            c.strokePath()
            if lit { c.fillEllipse(in: CGRect(x: 80, y: 74, width: 12, height: 12)) }
        case .titan:
            ScoutInsignia.drawMenuGlyph(in: c, lit: lit)
        case .bleach:
            HollowMask.drawMenuGlyph(in: c, lit: lit)
        }
    }
}
