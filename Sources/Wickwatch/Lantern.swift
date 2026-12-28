import SwiftUI

// All lantern geometry is drawn in a 120-point square.
struct Lantern: View {
    var lit: Bool
    var privacy: Bool = false
    var theme: WickwatchTheme = .classic

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 120
            var c = context
            c.translateBy(x: (size.width - 120 * scale) / 2, y: (size.height - 120 * scale) / 2)
            c.scaleBy(x: scale, y: scale)
            if theme != .classic {
                ThemeEmblem.draw(in: c, theme: theme, lit: lit, privacy: privacy)
                return
            }

            let bronze = Color(red: 0.80, green: 0.56, blue: 0.33)
            let bronzeHighlight = Color(red: 0.94, green: 0.74, blue: 0.48)
            let metalDark = Color(red: 0.11, green: 0.19, blue: 0.21)
            let metalMid = Color(red: 0.18, green: 0.29, blue: 0.30)
            let edge = Color(red: 0.56, green: 0.70, blue: 0.67)
            let amber = Color(red: 1.0, green: 0.73, blue: 0.30)
            let amberCore = Color(red: 1.0, green: 0.93, blue: 0.68)
            let privacyGlow = Color(red: 0.44, green: 0.56, blue: 1.0)

            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
                Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
            }
            func line(_ points: [CGPoint]) -> Path {
                Path { p in p.addLines(points) }
            }

            // Ambient bloom when lit or privacy-shielded
            if privacy {
                c.fill(
                    Path(ellipseIn: CGRect(x: 2, y: 2, width: 116, height: 116)),
                    with: .radialGradient(
                        Gradient(colors: [privacyGlow.opacity(0.55), privacyGlow.opacity(0.14), privacyGlow.opacity(0)]),
                        center: CGPoint(x: 60, y: 64), startRadius: 6, endRadius: 58
                    )
                )
            } else if lit {
                c.fill(
                    Path(ellipseIn: CGRect(x: 2, y: 2, width: 116, height: 116)),
                    with: .radialGradient(
                        Gradient(colors: [amber.opacity(0.68), amber.opacity(0.18), amber.opacity(0)]),
                        center: CGPoint(x: 60, y: 64), startRadius: 6, endRadius: 58
                    )
                )
            }

            // Top handle bail
            var bail = Path()
            bail.move(to: CGPoint(x: 39, y: 37))
            bail.addQuadCurve(to: CGPoint(x: 81, y: 37), control: CGPoint(x: 60, y: -10))
            c.stroke(bail, with: .color(metalDark), style: StrokeStyle(lineWidth: 7.5, lineCap: .round))
            c.stroke(bail, with: .color(edge.opacity(0.9)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))

            // Glass chamber with layered depth
            let glass = rect(37, 42, 46, 47, 13)
            let glassGradient: Gradient
            if privacy {
                glassGradient = Gradient(colors: [
                    Color(red: 0.56, green: 0.68, blue: 1.0),
                    Color(red: 0.23, green: 0.31, blue: 0.58)
                ])
            } else if lit {
                glassGradient = Gradient(colors: [amberCore, amber, Color(red: 0.92, green: 0.52, blue: 0.16)])
            } else {
                glassGradient = Gradient(colors: [edge.opacity(0.75), metalMid, metalDark])
            }
            c.fill(glass, with: .linearGradient(glassGradient,
                                                startPoint: CGPoint(x: 36, y: 42),
                                                endPoint: CGPoint(x: 84, y: 89)))
            c.stroke(glass, with: .color(metalDark), lineWidth: 3)

            // Subtle glass specular highlight
            let specular = rect(41, 46, 7, 25, 3.5)
            c.fill(specular, with: .linearGradient(
                Gradient(colors: [.white.opacity(lit ? 0.52 : 0.24), .white.opacity(0.02)]),
                startPoint: CGPoint(x: 41, y: 46), endPoint: CGPoint(x: 48, y: 71)
            ))

            // Inner wick / flame / crescent
            if privacy {
                // Sleek crescent shield inside the chamber when physical display is disconnected
                var moon = Path()
                moon.addArc(center: CGPoint(x: 60, y: 65), radius: 11, startAngle: .degrees(-55), endAngle: .degrees(235), clockwise: false)
                moon.addArc(center: CGPoint(x: 65, y: 62), radius: 9.5, startAngle: .degrees(215), endAngle: .degrees(-35), clockwise: true)
                moon.closeSubpath()
                c.fill(moon, with: .color(.white.opacity(0.95)))
            } else if lit {
                var outerFlame = Path()
                outerFlame.move(to: CGPoint(x: 61, y: 50))
                outerFlame.addQuadCurve(to: CGPoint(x: 51, y: 76), control: CGPoint(x: 44, y: 67))
                outerFlame.addQuadCurve(to: CGPoint(x: 66, y: 76), control: CGPoint(x: 59, y: 85))
                outerFlame.addQuadCurve(to: CGPoint(x: 61, y: 50), control: CGPoint(x: 74, y: 66))
                c.fill(outerFlame, with: .color(.white.opacity(0.95)))

                var innerCore = Path()
                innerCore.move(to: CGPoint(x: 60, y: 60))
                innerCore.addQuadCurve(to: CGPoint(x: 55.5, y: 75), control: CGPoint(x: 52.5, y: 70))
                innerCore.addQuadCurve(to: CGPoint(x: 63.5, y: 75), control: CGPoint(x: 59.5, y: 79))
                innerCore.addQuadCurve(to: CGPoint(x: 60, y: 60), control: CGPoint(x: 66.5, y: 69))
                c.fill(innerCore, with: .color(amberCore))
            } else {
                c.stroke(line([.init(x: 53, y: 69), .init(x: 58, y: 72), .init(x: 63, y: 72), .init(x: 68, y: 69)]),
                         with: .color(metalDark), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }

            // Side bronze guard rails with subtle highlight
            for x: CGFloat in [32, 88] {
                let rail = line([.init(x: x, y: 47), .init(x: x + (x < 60 ? -3 : 3), y: 75), .init(x: x, y: 90)])
                c.stroke(rail, with: .color(bronze), style: StrokeStyle(lineWidth: 4.2, lineCap: .round, lineJoin: .round))
                c.stroke(rail, with: .color(bronzeHighlight.opacity(0.55)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
            }

            // Top & bottom metallic caps
            for (x, y, w, h) in [(39, 31, 42, 11), (29, 39, 62, 8), (33, 85, 54, 9), (30, 93, 60, 9)] {
                let band = rect(CGFloat(x), CGFloat(y), CGFloat(w), CGFloat(h), 4)
                c.fill(band, with: .linearGradient(
                    Gradient(colors: [metalMid, metalDark]),
                    startPoint: CGPoint(x: CGFloat(x), y: CGFloat(y)),
                    endPoint: CGPoint(x: CGFloat(x), y: CGFloat(y + h))
                ))
                c.stroke(band, with: .color(edge.opacity(0.85)), lineWidth: 1.4)
            }
            c.fill(rect(52, 87, 16, 4, 2), with: .color(bronzeHighlight))
        }
        .accessibilityHidden(true)
    }
}

struct AppArtwork: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 228)
                .fill(LinearGradient(colors: [.init(red: 0.11, green: 0.25, blue: 0.24), .init(red: 0.04, green: 0.10, blue: 0.13)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            Lantern(lit: true).padding(48)
        }.padding(52).frame(width: 1024, height: 1024)
    }
}

@MainActor
func writeArtwork(to path: String) throws {
    let renderer = ImageRenderer(content: AppArtwork())
    guard let image = renderer.cgImage,
          let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        throw CocoaError(.fileWriteUnknown)
    }
    try data.write(to: URL(fileURLWithPath: path))
}
